import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/repeated_ways.dart';
import 'package:assay/src/rules/same_code.dart';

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
/// Two more shapes decide nothing, each with a message of its own. An `if`
/// with no `else` whose branch leaves is the same as the code after it:
/// `if (ready) return value; return value;`, see [repeatsWhatFollows]. And
/// an inner `if` repeats the condition of an `if` it stands in, with
/// nothing between that can change what the condition reads, so that it
/// always holds, see [innerRepeatsOf].
///
/// A violation of identical branches, or of a branch that repeats what
/// follows, covers the head of the `if`, from the keyword to the closing
/// parenthesis, or the whole conditional expression. A violation of a
/// repeated condition covers the condition that repeats.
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

  /// The message of a violation at an `if` whose branch repeats what
  /// follows it.
  static const repeatsWhatFollowsMessage =
      "This choice decides nothing: the branch of the 'if' does what the "
      'code after it does anyway.';

  /// How to fix a violation at an `if` whose branch repeats what follows it.
  static const repeatsWhatFollowsHowToFix =
      "Drop the 'if' and keep the code after it, or make the branch do what "
      'was meant.';

  /// The message of a violation at a condition that repeats the condition
  /// of an enclosing `if`.
  static const innerRepeatMessage =
      "This condition repeats the condition of an enclosing 'if', and "
      'nothing between changes what it reads, so it always holds here.';

  /// How to fix a violation at a condition that repeats an enclosing one.
  static const innerRepeatHowToFix =
      'Drop the inner test, or test what was meant.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final places = <_Place>[];
    unit.unit.accept(_EqualBranchCollector(places));
    places.sort((a, b) => a.first.offset.compareTo(b.first.offset));
    return [
      for (final place in places)
        _withText(violationBetween(unit, place.first, place.last), place.kind),
    ];
  }

  /// [general] with the message and the how-to-fix text of [kind].
  static Violation _withText(Violation general, _Kind kind) => switch (kind) {
    _Kind.general => general,
    _Kind.repeatsWhatFollows => Violation(
      rule: general.rule,
      file: general.file,
      range: general.range,
      message: repeatsWhatFollowsMessage,
      howToFix: repeatsWhatFollowsHowToFix,
    ),
    _Kind.innerRepeat => Violation(
      rule: general.rule,
      file: general.file,
      range: general.range,
      message: innerRepeatMessage,
      howToFix: innerRepeatHowToFix,
    ),
  };
}

/// Which text a violation has.
enum _Kind { general, repeatsWhatFollows, innerRepeat }

/// The stretch of source one violation covers, from the start of `first` to
/// the end of `last`, and which text it has.
typedef _Place = ({SyntacticEntity first, SyntacticEntity last, _Kind kind});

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
    if (repeatsWhatFollows(node)) {
      _add(node.ifKeyword, node.rightParenthesis, _Kind.repeatsWhatFollows);
    }
    for (final repeat in innerRepeatsOf(node)) {
      _add(repeat, repeat, _Kind.innerRepeat);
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
    if (sameCode(node.thenExpression, node.elseExpression)) {
      _add(node, node, _Kind.general);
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
        _add(
          links[later].conditionStart,
          links[later].conditionEnd,
          _Kind.general,
        );
      }
    }

    final lastElse = chain.lastElse;
    if (lastElse == null) return;
    // The first `if` from which on every branch is the last `else` again.
    var from = links.length;
    while (from > 0 &&
        !links[from - 1].declaresVariable &&
        sameCode(links[from - 1].branch, lastElse)) {
      from--;
    }
    if (from < links.length) {
      _add(links[from].ifKeyword, links[from].rightParenthesis, _Kind.general);
    }
  }

  /// Adds the place from [first] to [last] of the kind [kind], once: an
  /// inner condition is found by each `if` around it that it repeats.
  void _add(SyntacticEntity first, SyntacticEntity last, _Kind kind) {
    final place = (first: first, last: last, kind: kind);
    if (!_places.contains(place)) _places.add(place);
  }

  static bool _sameCondition(_Link a, _Link b) => sameTokensBetween(
    a.conditionStart.beginToken,
    a.conditionEnd.endToken,
    b.conditionStart.beginToken,
    b.conditionEnd.endToken,
  );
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

  static bool _declaresVariable(CaseClause caseClause) =>
      patternDeclaresVariable(caseClause.guardedPattern.pattern);
}
