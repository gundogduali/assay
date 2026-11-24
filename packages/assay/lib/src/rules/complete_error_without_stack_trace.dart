import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a call of `completeError` of a `Completer` with the error alone
/// inside a `catch` clause: `completer.completeError(error)`.
///
/// The future of the completer then fails with a stack trace of its own,
/// which shows where `completeError` was called and not where the error
/// came from, though the `catch` clause has that trace at hand, named or
/// not. A call outside a `catch` clause is not reported, since no trace of
/// the error is there to give.
///
/// A violation covers the call. Its fix gives the clause's stack trace as
/// the second argument, and names it `stackTrace` in the clause where the
/// clause does not name it yet. It is not offered where the clause names
/// it `_`, where the clause catches nothing by name (`on Error { }`), or
/// where `stackTrace` already names something in the clause.
final class CompleteErrorWithoutStackTrace extends Rule {
  /// Creates the rule.
  const CompleteErrorWithoutStackTrace();

  @override
  String get name => 'complete_error_without_stack_trace';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'The future fails with the error alone, so its stack trace shows this '
      'call and not where the error came from, though the catch clause has '
      'that trace.';

  @override
  String get howToFix =>
      "Pass the catch clause's stack trace as the second argument of "
      'completeError.';

  @override
  RuleFix get fix => const RuleFix(
    description: "Pass the catch clause's stack trace",
    write: _passTrace,
    isAvailableAt: _canPassTrace,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final calls = <MethodInvocation>[];
    unit.unit.accept(_TracelessCalls(calls));
    return [for (final call in calls) violationAt(unit, call)];
  }
}

/// Collects each call of `completeError` with one argument inside a
/// `catch` clause.
final class _TracelessCalls extends RecursiveAstVisitor<void> {
  _TracelessCalls(this._calls);

  final List<MethodInvocation> _calls;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (_isCompleteError(node) &&
        node.argumentList.arguments.length == 1 &&
        _clauseOf(node) != null) {
      _calls.add(node);
    }
    super.visitMethodInvocation(node);
  }
}

/// Whether [node] calls `completeError` of the `Completer` of `dart:async`.
bool _isCompleteError(MethodInvocation node) {
  final called = node.methodName.element?.baseElement;
  final owner = called?.enclosingElement;
  return node.methodName.name == 'completeError' &&
      called is MethodElement &&
      owner is InterfaceElement &&
      owner.name == 'Completer' &&
      owner.library.isDartAsync;
}

/// The innermost `catch` clause whose body holds [node], or `null`.
CatchClause? _clauseOf(AstNode node) {
  var child = node;
  for (var parent = node.parent; parent != null; parent = parent.parent) {
    if (parent is CatchClause && identical(parent.body, child)) return parent;
    child = parent;
  }
  return null;
}

/// Where the fix of the violation at [site] passes the stack trace, under
/// which name, and where the clause declares it if it does not yet; `null`
/// where the fix is not offered.
({int passAt, String name, int? declareAt})? _planAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final clause = node is MethodInvocation ? _clauseOf(node) : null;
  final arguments = node is MethodInvocation
      ? node.argumentList.arguments
      : const <Argument>[];
  if (clause == null || arguments.length != 1) return null;
  final passAt = arguments.single.end;
  final named = clause.stackTraceParameter?.name.lexeme;
  if (named != null) {
    return named == '_' ? null : (passAt: passAt, name: named, declareAt: null);
  }
  final exception = clause.exceptionParameter;
  if (exception == null || _usesName(clause, _traceName)) return null;
  return (passAt: passAt, name: _traceName, declareAt: exception.end);
}

/// The name the fix gives a stack trace that the clause does not name.
const _traceName = 'stackTrace';

/// Whether [name] is used anywhere in [clause].
bool _usesName(CatchClause clause, String name) {
  final finder = _NameFinder(name);
  clause.accept(finder);
  return finder.found;
}

/// Finds an identifier of one name.
final class _NameFinder extends RecursiveAstVisitor<void> {
  _NameFinder(this._name);

  final String _name;

  /// Whether the name was found.
  bool found = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == _name) found = true;
  }
}

bool _canPassTrace(FixSite site) => _planAt(site) != null;

void _passTrace(FixSite site, DartFileEditBuilder builder) {
  final plan = _planAt(site);
  if (plan == null) return;
  final declareAt = plan.declareAt;
  if (declareAt != null) {
    builder.addSimpleInsertion(declareAt, ', ${plan.name}');
  }
  builder.addSimpleInsertion(plan.passAt, ', ${plan.name}');
}
