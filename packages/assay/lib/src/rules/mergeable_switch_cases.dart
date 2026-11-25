import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/same_code.dart';

/// Reports a case of a `switch`, a statement or an expression, whose body
/// is the same code as the body of an earlier case of the same switch,
/// where the two can be merged into one case without changing which
/// value goes where: `case Size.small: return layoutTight(child);` beside
/// `case Size.medium: return layoutTight(child);`. One body written twice
/// has to be changed twice.
///
/// Two cases can be merged where they stand next to each other, or where
/// they and every case between them match constants, so that no value
/// matches two of them and their order does not matter. A `default` or a
/// `_` last can take an earlier case of constants in the same way. Bodies
/// are the same code as `no_equal_branches` compares branches, and more:
/// every name refers to the same declaration and has the same static type
/// in both, so that a body that reads a member the case's pattern made
/// reachable, `case Failure(): show(state.error);` beside
/// `case Timeout(): show(state.error);`, is not reported, since the
/// merged case would know `state` only by its own type.
///
/// Not reported, as merging is no improvement or not possible there: a
/// body that only leaves or only names or builds a value without
/// computing anything, `break;`, `return;`, `return null;`, `=> -1`,
/// `=> Colors.red`, `=> theme.colorScheme.primary`, `=> const Padding()`,
/// which reads as a table of values; a case with a comment in it or
/// right after it, which explains it apart; a case whose pattern declares a
/// variable; a case of a statement with a label; and in an expression a
/// case with a `when` clause, which `||` cannot join. Cases of a statement
/// that share one body already count as one case.
///
/// A violation covers the later case's head: from `case` to the colon,
/// or the pattern of a case of an expression. There is no fix: where the
/// merged case stands and how it is written is the author's.
final class MergeableSwitchCases extends Rule {
  /// Creates the rule.
  const MergeableSwitchCases();

  @override
  String get name => 'mergeable_switch_cases';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This case does what an earlier case of the same switch does, and the '
      'two can share one body.';

  @override
  String get howToFix =>
      'Merge the two cases into one: join their patterns with || or list '
      'them before one body.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final heads = <_Head>[];
    unit.unit.accept(_MergeableCases(heads));
    return [
      for (final (first, last) in heads) violationBetween(unit, first, last),
    ];
  }
}

/// The first and the last of what a violation covers: the head of a case.
typedef _Head = (SyntacticEntity, SyntacticEntity);

/// One case of a switch as the rule judges it: the patterns that lead to
/// its body, whether they all match constants or match anything, whether
/// it may be merged at all, the body, and the head a violation covers.
typedef _Case = ({
  _Match match,
  bool isMergeable,
  List<AstNode> body,
  _Head head,
});

/// What the patterns of a case match.
enum _Match { constants, anything, other }

/// Collects the head of each case that can be merged with an earlier one.
final class _MergeableCases extends RecursiveAstVisitor<void> {
  _MergeableCases(this._heads);

  final List<_Head> _heads;

  @override
  void visitSwitchStatement(SwitchStatement node) {
    _judge(_casesOfStatement(node.members));
    super.visitSwitchStatement(node);
  }

  @override
  void visitSwitchExpression(SwitchExpression node) {
    _judge([for (final one in node.cases) _caseOfExpression(one)]);
    super.visitSwitchExpression(node);
  }

  void _judge(List<_Case> cases) {
    for (final (index, later) in cases.indexed) {
      if (!later.isMergeable) continue;
      for (var earlier = 0; earlier < index; earlier++) {
        if (_canMerge(cases, earlier, index)) {
          _heads.add(later.head);
          break;
        }
      }
    }
  }
}

/// Whether the case at [earlier] of [cases] and the one at [later] have
/// the same body and can be merged.
bool _canMerge(List<_Case> cases, int earlier, int later) {
  final first = cases[earlier];
  if (!first.isMergeable || !_sameBodies(first.body, cases[later].body)) {
    return false;
  }
  if (later == earlier + 1) return true;
  final between = cases.sublist(earlier, later);
  return between.every((one) => one.match == _Match.constants) &&
      cases[later].match != _Match.other;
}

/// Whether the bodies [a] and [b] are the same code whose every name
/// refers to the same declaration in both, or to one each body declares
/// itself at the same place: a member that a body reaches only because
/// its case made the value of the switch a subtype is not found once the
/// cases are merged.
bool _sameBodies(List<AstNode> a, List<AstNode> b) {
  if (a.length != b.length) return false;
  for (var index = 0; index < a.length; index++) {
    if (!sameCode(a[index], b[index]) || !_sameReferences(a[index], b[index])) {
      return false;
    }
  }
  return true;
}

bool _sameReferences(AstNode a, AstNode b) {
  final namesOfA = _namesIn(a);
  final namesOfB = _namesIn(b);
  if (namesOfA.length != namesOfB.length) return false;
  for (var index = 0; index < namesOfA.length; index++) {
    final ofA = namesOfA[index].element?.baseElement;
    final ofB = namesOfB[index].element?.baseElement;
    if (ofA != ofB && !(_isDeclaredIn(ofA, a) && _isDeclaredIn(ofB, b))) {
      return false;
    }
    if (namesOfA[index].staticType != namesOfB[index].staticType) return false;
  }
  return true;
}

List<SimpleIdentifier> _namesIn(AstNode node) {
  final names = <SimpleIdentifier>[];
  node.accept(_Names(names));
  return names;
}

/// Whether [element] is a local variable, a local function or a
/// parameter declared inside [node].
bool _isDeclaredIn(Element? element, AstNode node) {
  if (element is! LocalElement && element is! FormalParameterElement) {
    return false;
  }
  final offset = element?.firstFragment.offset;
  return offset != null && offset >= node.offset && offset < node.end;
}

/// Collects the simple names of a stretch of code, in source order.
final class _Names extends RecursiveAstVisitor<void> {
  _Names(this._names);

  final List<SimpleIdentifier> _names;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) => _names.add(node);
}

/// The cases of a switch statement of [members]: each run of members that
/// ends in one with statements is one case.
List<_Case> _casesOfStatement(List<SwitchMember> members) {
  final cases = <_Case>[];
  var run = <SwitchMember>[];
  for (final member in members) {
    run.add(member);
    if (member.statements.isEmpty) continue;
    cases.add(_caseOfRun(run));
    run = [];
  }
  return cases;
}

_Case _caseOfRun(List<SwitchMember> run) {
  final last = run.last;
  final head = run.first;
  final patterns = [
    for (final member in run)
      if (member is SwitchPatternCase) member.guardedPattern,
  ];
  final hasDefault = run.any((member) => member is SwitchDefault);
  return (
    match: hasDefault ? _Match.anything : _matchOf(patterns),
    isMergeable:
        run.every((member) => member.labels.isEmpty) &&
        !patterns.any((guarded) => patternDeclaresVariable(guarded.pattern)) &&
        !_isTrivialStatements(last.statements) &&
        !_isCommented(head.keyword, last.statements.last.endToken),
    body: last.statements,
    head: (head.keyword, head.colon),
  );
}

_Case _caseOfExpression(SwitchExpressionCase node) {
  final guarded = node.guardedPattern;
  return (
    match: _matchOf([guarded]),
    isMergeable:
        guarded.whenClause == null &&
        !patternDeclaresVariable(guarded.pattern) &&
        !_isTrivialValue(node.expression) &&
        !_isCommented(guarded.beginToken, node.expression.endToken),
    body: [node.expression],
    head: (guarded, guarded),
  );
}

/// Whether a comment stands in a case, from before its first token [head]
/// to after its last token [end], a comma after it included: a case
/// explained apart is kept apart on purpose.
bool _isCommented(Token head, Token end) {
  var after = end.next;
  if (after != null && after.type == TokenType.COMMA) after = after.next;
  for (Token? token = head; token != null; token = token.next) {
    if (token.precedingComments != null) return true;
    if (token == after || token.isEof) break;
  }
  return false;
}

/// What the guarded patterns [patterns] of one case match together.
_Match _matchOf(List<GuardedPattern> patterns) {
  if (patterns.any((guarded) => guarded.whenClause != null)) {
    return _Match.other;
  }
  final kinds = {for (final guarded in patterns) _kindOf(guarded.pattern)};
  if (kinds.contains(_Match.anything)) return _Match.anything;
  return kinds.length == 1 ? kinds.single : _Match.other;
}

_Match _kindOf(DartPattern pattern) => switch (pattern.unParenthesized) {
  ConstantPattern() => _Match.constants,
  WildcardPattern(type: null) => _Match.anything,
  LogicalOrPattern(:final leftOperand, :final rightOperand)
      when _kindOf(leftOperand) == _Match.constants &&
          _kindOf(rightOperand) == _Match.constants =>
    _Match.constants,
  _ => _Match.other,
};

/// Whether [statements] only leave, or only give back a literal or a
/// constant.
bool _isTrivialStatements(List<Statement> statements) {
  if (statements.length != 1) return false;
  return switch (statements.single) {
    BreakStatement(label: null) || ContinueStatement(label: null) => true,
    ReturnStatement(:final expression) =>
      expression == null || _isTrivialValue(expression),
    _ => false,
  };
}

/// Whether [expression] names or builds one value without computing
/// anything: a literal, a negative number, a name or a chain of names
/// read one from the other, `this`, or a `const` collection or object.
/// A collection that is not `const`, a string with interpolation, a call
/// and an operator compute.
bool _isTrivialValue(Expression expression) =>
    switch (expression.unParenthesized) {
      TypedLiteral(:final isConst) => isConst,
      StringInterpolation() => false,
      Literal() || SimpleIdentifier() || ThisExpression() => true,
      PrefixedIdentifier() => true,
      PropertyAccess(:final target?, :final operator) =>
        operator.lexeme == '.' && _isTrivialValue(target),
      PrefixExpression(:final operator, :final operand) =>
        operator.lexeme == '-' && operand is Literal,
      InstanceCreationExpression(:final isConst) => isConst,
      _ => false,
    };
