import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each catch clause that does nothing with the error it caught.
///
/// A clause does nothing with its error when its body is empty or holds only
/// comments. A clause that catches every error (it names no type, or it names
/// `Object`, `Exception`, `Error` or `dynamic`) also does nothing with its
/// error when its body neither rethrows nor uses the error or its stack
/// trace anywhere. A clause on one specific type of error that has code in
/// its body is taken as a decision about that error and is not reported.
///
/// Each violation covers the head of the clause: from its `on` or `catch`
/// keyword to the end of what stands before its body.
final class AvoidSwallowedErrors extends Rule {
  /// Creates the rule.
  const AvoidSwallowedErrors();

  @override
  String get name => 'avoid_swallowed_errors';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This catch clause discards the error it caught, so the failure '
      'leaves no trace.';

  @override
  String get howToFix =>
      'Rethrow the error, pass it to a logging or reporting call, or carry '
      'it in the value you return or throw.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final clauses = <CatchClause>[];
    unit.unit.accept(_SwallowingClauseCollector(clauses));
    return [
      for (final clause in clauses)
        violationBetween(
          unit,
          clause.onKeyword ?? clause.catchKeyword ?? clause.beginToken,
          clause.rightParenthesis ?? clause.exceptionType ?? clause.beginToken,
        ),
    ];
  }
}

/// Collects every catch clause that does nothing with its error, in source
/// order.
final class _SwallowingClauseCollector extends RecursiveAstVisitor<void> {
  _SwallowingClauseCollector(this._clauses);

  final List<CatchClause> _clauses;

  @override
  void visitCatchClause(CatchClause node) {
    if (_swallows(node)) _clauses.add(node);
    super.visitCatchClause(node);
  }

  static bool _swallows(CatchClause clause) {
    if (_doesNothing(clause.body)) return true;
    if (!_catchesEveryError(clause)) return false;
    final finder = _ErrorUseFinder({
      ?clause.exceptionParameter?.declaredFragment?.element,
      ?clause.stackTraceParameter?.declaredFragment?.element,
    });
    clause.body.accept(finder);
    return !finder.found;
  }

  /// Whether [block] holds no code: nothing at all, only comments, or only
  /// empty statements and blocks that hold no code themselves.
  static bool _doesNothing(Block block) => block.statements.every(
    (statement) => switch (statement) {
      EmptyStatement() => true,
      Block() => _doesNothing(statement),
      _ => false,
    },
  );

  /// Whether [clause] catches every error, or every error of one of the two
  /// root classes of errors: it names no type, or it names `Object`,
  /// `Exception`, `Error` or `dynamic`.
  static bool _catchesEveryError(CatchClause clause) {
    final type = clause.exceptionType?.type;
    if (type == null || type is DynamicType || type.isDartCoreObject) {
      return true;
    }
    return type is InterfaceType &&
        type.element.library.isDartCore &&
        _rootErrorClasses.contains(type.element.name);
  }

  static const _rootErrorClasses = {'Exception', 'Error'};
}

/// Finds out whether the body of a catch clause rethrows its error or uses
/// one of the variables the clause declares.
final class _ErrorUseFinder extends RecursiveAstVisitor<void> {
  _ErrorUseFinder(this._caught);

  /// The variables of the clause: its error and its stack trace.
  final Set<Element> _caught;

  /// Whether the body rethrows or uses one of [_caught].
  bool found = false;

  /// How many catch clauses inside the body enclose the node being visited.
  int _clausesInside = 0;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (_caught.contains(node.element)) found = true;
  }

  @override
  void visitRethrowExpression(RethrowExpression node) {
    // Inside another catch clause, `rethrow` throws the error of that one.
    if (_clausesInside == 0) found = true;
  }

  @override
  void visitCatchClause(CatchClause node) {
    _clausesInside++;
    super.visitCatchClause(node);
    _clausesInside--;
  }
}
