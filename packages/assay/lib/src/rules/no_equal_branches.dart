import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each choice that decides nothing, because both ways through it
/// are the same.
///
/// There are two cases. The branches are identical: an `if` with an `else`,
/// as a statement or as an element of a collection, whose every branch holds
/// the same tokens, or a conditional expression whose two expressions do. Or
/// a condition is repeated: one `if` of an if/else-if chain has the tokens of
/// the condition of an earlier `if` of the same chain, so its branch is never
/// reached.
///
/// Two stretches of source are the same when they hold the same tokens in
/// the same order. Whitespace and comments are no tokens; everything else is,
/// so a pair of braces, the kind of a quote or one more pair of parentheses
/// makes two stretches differ.
///
/// Two branches of the same tokens are identical only when every name and
/// every operator in them means the same in both. A condition that tests
/// the type of a variable gives the variable another type in each branch,
/// and `value.describe()` can then be the method of another extension in
/// each: such branches differ, and are not reported.
///
/// An if/else-if chain is judged as a whole and from its end: the `if` that
/// is reported is the first one from which on every branch, the last `else`
/// included, is identical. A chain without a last `else` has a way that does
/// nothing and is never reported for its branches. An `if` whose `case`
/// declares a variable is not compared with what follows it, because its own
/// branch sees that variable and the others do not.
///
/// A violation of identical branches covers the head of the `if`, from the
/// keyword to the closing parenthesis, or the whole conditional expression.
/// A violation of a repeated condition covers the condition that repeats.
final class NoEqualBranches extends Rule {
  /// Creates the rule.
  const NoEqualBranches();

  @override
  String get name => 'no_equal_branches';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This choice decides nothing: its branches are identical, or its '
      'condition repeats an earlier condition of the same chain.';

  @override
  String get howToFix =>
      'Keep one copy of identical branches and drop the condition; for a '
      'repeated condition, write the condition that was meant or delete its '
      'branch.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final places = <_Place>[];
    unit.unit.accept(_EqualBranchCollector(places));
    places.sort((a, b) => a.first.offset.compareTo(b.first.offset));
    return [
      for (final place in places)
        violationBetween(unit, place.first, place.last),
    ];
  }
}

/// The stretch of source one violation covers: from the start of `first` to
/// the end of `last`.
typedef _Place = ({SyntacticEntity first, SyntacticEntity last});

/// Collects the place of every choice whose branches are identical and of
/// every condition that repeats an earlier one of its chain.
final class _EqualBranchCollector extends RecursiveAstVisitor<void> {
  _EqualBranchCollector(this._places);

  final List<_Place> _places;

  @override
  void visitIfStatement(IfStatement node) {
    // An `if` that is the `else` of another is judged with the chain it is
    // in, from the first `if` of that chain.
    final parent = node.parent;
    if (parent is! IfStatement || !identical(parent.elseStatement, node)) {
      _judge(_Chain.ofStatement(node));
    }
    super.visitIfStatement(node);
  }

  @override
  void visitIfElement(IfElement node) {
    final parent = node.parent;
    if (parent is! IfElement || !identical(parent.elseElement, node)) {
      _judge(_Chain.ofElement(node));
    }
    super.visitIfElement(node);
  }

  @override
  void visitConditionalExpression(ConditionalExpression node) {
    if (_sameCode(node.thenExpression, node.elseExpression)) {
      _places.add((first: node, last: node));
    }
    super.visitConditionalExpression(node);
  }

  void _judge(_Chain chain) {
    final links = chain.links;
    for (var later = 1; later < links.length; later++) {
      final repeats = links
          .take(later)
          .any((earlier) => _sameCondition(earlier, links[later]));
      if (repeats) {
        _places.add((
          first: links[later].conditionStart,
          last: links[later].conditionEnd,
        ));
      }
    }

    final lastElse = chain.lastElse;
    if (lastElse == null) return;
    // The first `if` from which on every branch is the last `else` again.
    var from = links.length;
    while (from > 0 &&
        !links[from - 1].declaresVariable &&
        _sameCode(links[from - 1].branch, lastElse)) {
      from--;
    }
    if (from < links.length) {
      _places.add((
        first: links[from].ifKeyword,
        last: links[from].rightParenthesis,
      ));
    }
  }

  static bool _sameCondition(_Link a, _Link b) => _sameTokensBetween(
    a.conditionStart.beginToken,
    a.conditionEnd.endToken,
    b.conditionStart.beginToken,
    b.conditionEnd.endToken,
  );

  /// Whether the branches [a] and [b] hold the same tokens, and mean the
  /// same declarations by them.
  static bool _sameCode(AstNode a, AstNode b) =>
      _sameTokensBetween(a.beginToken, a.endToken, b.beginToken, b.endToken) &&
      _Meanings.of(a).areThoseOf(_Meanings.of(b));

  /// Whether the tokens from [firstA] to [lastA] are, one by one, the tokens
  /// from [firstB] to [lastB]. Comments are no tokens of the stream and so
  /// take no part.
  static bool _sameTokensBetween(
    Token firstA,
    Token lastA,
    Token firstB,
    Token lastB,
  ) {
    Token? a = firstA;
    Token? b = firstB;
    while (a != null && b != null) {
      if (a.type != b.type || a.lexeme != b.lexeme) return false;
      final endOfA = identical(a, lastA);
      final endOfB = identical(b, lastB);
      if (endOfA || endOfB) return endOfA && endOfB;
      a = a.next;
      b = b.next;
    }
    return false;
  }
}

/// What the names and the operators of one branch mean, in source order.
///
/// A name means the declaration it resolves to, with two exceptions that
/// make two branches of the same tokens agree where they do the same. What a
/// branch declares for itself, a variable, a parameter or a function, is
/// meant by where in the branch it is declared. And a member that an object
/// has is meant by its name: which declaration of it runs is decided by the
/// object and not by the type the branch knows it under, so `toString()` on
/// a variable is the same call whether the variable was tested to be an
/// `int` or not. A member of an extension or of an extension type is chosen
/// by that type, and is meant by its declaration.
final class _Meanings extends UnifyingAstVisitor<void> {
  _Meanings._(this._branch);

  /// Reads what the names and the operators of [branch] mean.
  factory _Meanings.of(AstNode branch) {
    final meanings = _Meanings._(branch);
    branch.accept(meanings);
    return meanings;
  }

  final AstNode _branch;

  final List<Object?> _meanings = [];

  /// Whether these are the meanings of [other], a branch of the same tokens.
  bool areThoseOf(_Meanings other) {
    if (_meanings.length != other._meanings.length) return false;
    for (var index = 0; index < _meanings.length; index++) {
      if (_meanings[index] != other._meanings[index]) return false;
    }
    return true;
  }

  @override
  void visitNode(AstNode node) {
    if (node is SimpleIdentifier) {
      _meanings.add(_meaningOf(node.element?.baseElement));
    } else if (node is MethodReferenceExpression) {
      _meanings.add(_meaningOf(node.element?.baseElement));
    }
    super.visitNode(node);
  }

  Object? _meaningOf(Element? element) {
    final offset = element is LocalElement
        ? element.firstFragment.nameOffset
        : null;
    if (offset != null && offset >= _branch.offset && offset < _branch.end) {
      return offset - _branch.offset;
    }
    return _isChosenByTheObject(element) ? (member: element?.name) : element;
  }

  /// Whether [element] is a member that an object of a class, a mixin or an
  /// enum has, so that the object decides which declaration of it runs.
  static bool _isChosenByTheObject(Element? element) {
    final isOfAnObject = switch (element) {
      MethodElement(:final isStatic) ||
      PropertyAccessorElement(:final isStatic) => !isStatic,
      _ => false,
    };
    final holder = element?.enclosingElement;
    return isOfAnObject &&
        (holder is ClassElement ||
            holder is MixinElement ||
            holder is EnumElement);
  }
}

/// One if/else-if chain: an `if`, the `if` that is its `else`, and so on, as
/// statements or as elements of a collection.
final class _Chain {
  const _Chain._(this.links, this.lastElse);

  /// The chain that starts at the if statement [first].
  factory _Chain.ofStatement(IfStatement first) {
    final links = <_Link>[];
    Statement? current = first;
    while (current is IfStatement) {
      links.add(
        _Link(
          ifKeyword: current.ifKeyword,
          rightParenthesis: current.rightParenthesis,
          expression: current.expression,
          caseClause: current.caseClause,
          branch: current.thenStatement,
        ),
      );
      current = current.elseStatement;
    }
    return _Chain._(links, current);
  }

  /// The chain that starts at the if element [first].
  factory _Chain.ofElement(IfElement first) {
    final links = <_Link>[];
    CollectionElement? current = first;
    while (current is IfElement) {
      links.add(
        _Link(
          ifKeyword: current.ifKeyword,
          rightParenthesis: current.rightParenthesis,
          expression: current.expression,
          caseClause: current.caseClause,
          branch: current.thenElement,
        ),
      );
      current = current.elseElement;
    }
    return _Chain._(links, current);
  }

  /// Every `if` of the chain, from the first to the last.
  final List<_Link> links;

  /// The `else` that ends the chain, or `null` when the last `if` has none.
  final AstNode? lastElse;
}

/// One `if` of a chain: its head and the branch taken when it holds.
final class _Link {
  _Link({
    required this.ifKeyword,
    required this.rightParenthesis,
    required Expression expression,
    required CaseClause? caseClause,
    required this.branch,
  }) : conditionStart = expression,
       conditionEnd = caseClause ?? expression,
       declaresVariable = caseClause != null && _declaresVariable(caseClause);

  final Token ifKeyword;
  final Token rightParenthesis;

  /// The first and the last node of the condition: the expression, and its
  /// `case` when it has one.
  final AstNode conditionStart;
  final AstNode conditionEnd;

  /// Whether the `case` of the condition declares a variable, which only
  /// [branch] then sees.
  final bool declaresVariable;

  /// What is taken when the condition holds.
  final AstNode branch;

  static bool _declaresVariable(CaseClause caseClause) {
    final finder = _DeclaredVariableFinder();
    caseClause.guardedPattern.pattern.accept(finder);
    return finder.found;
  }
}

/// Finds out whether a pattern declares a variable.
final class _DeclaredVariableFinder extends RecursiveAstVisitor<void> {
  /// Whether the pattern declares at least one variable.
  bool found = false;

  @override
  void visitDeclaredVariablePattern(DeclaredVariablePattern node) {
    found = true;
  }
}
