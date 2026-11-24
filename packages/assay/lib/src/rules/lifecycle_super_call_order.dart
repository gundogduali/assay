import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/rule_core/line_edges.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/own_member_use.dart';

/// Reports a `super.initState()` that does not come first in the
/// `initState` of a Flutter `State`, and a `super.dispose()` that comes
/// before what still uses the state in its `dispose`.
///
/// What the state inherits, from Flutter and from the mixins it takes, is
/// set up by `super.initState()` and torn down by `super.dispose()`: code
/// before the first may use what is not set up yet, and code after the
/// second what is torn down already.
///
/// The call is looked at where it is a statement of the body of the method
/// itself. In `initState` it is reported when a statement other than an
/// `assert` comes before it. In `dispose` it is reported when a statement
/// after it, other than an `assert`, uses the state: a member of the
/// class, such as a field, a method, `widget` or `context`, with no target
/// or on `this`. A log line after `super.dispose()` is fine. A method that
/// leaves the call out is the analyzer's to report.
///
/// Each violation covers the statement of the call. Its fix moves the
/// statement to the start of `initState` or to the end of `dispose`. It is
/// not offered where the statement, the first or the last one shares its
/// line with other code, or where a `return` in `dispose` would skip the
/// moved call.
final class LifecycleSuperCallOrder extends Rule {
  /// Creates the rule.
  const LifecycleSuperCallOrder();

  @override
  String get name => 'lifecycle_super_call_order';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      "This inherited lifecycle call is out of place: 'super.initState()' "
      "comes first in 'initState', and 'super.dispose()' after everything "
      "that uses the State in 'dispose'.";

  @override
  String get howToFix =>
      "Move the call to the start of 'initState' or to the end of "
      "'dispose'.";

  @override
  RuleFix get fix => const RuleFix(
    description: 'Move the inherited call',
    write: _move,
    isAvailableAt: _isMovable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final misplaced = <ExpressionStatement>[];
    unit.unit.accept(_StateClassVisitor(misplaced));
    return [for (final call in misplaced) violationAt(unit, call)];
  }
}

const _initState = 'initState';
const _dispose = 'dispose';

/// Collects, in source order, the inherited lifecycle calls that are out of
/// place in each class that extends Flutter's `State`.
final class _StateClassVisitor extends RecursiveAstVisitor<void> {
  _StateClassVisitor(this._misplaced);

  final List<ExpressionStatement> _misplaced;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element == null || !isOrExtendsFlutterClass(element, 'State')) return;
    for (final member in node.body.members) {
      if (member is MethodDeclaration) {
        final call = _misplacedCallIn(member);
        if (call != null) _misplaced.add(call);
      }
    }
  }
}

/// The inherited lifecycle call of [method] that is out of place, or
/// `null` when it has none.
ExpressionStatement? _misplacedCallIn(MethodDeclaration method) {
  final name = method.name.lexeme;
  if (name != _initState && name != _dispose) return null;
  final statements = _statementsOf(method);
  final index = statements.indexWhere((s) => _isSuperCall(s, name));
  if (index < 0) return null;
  final others = name == _initState
      ? statements.take(index)
      : statements.skip(index + 1).where(_usesTheState);
  final misplaced = others.any((statement) => statement is! AssertStatement);
  return misplaced ? statements[index] as ExpressionStatement : null;
}

/// The statements of the block body of [method]; empty for any other body.
List<Statement> _statementsOf(MethodDeclaration method) => switch (method) {
  MethodDeclaration(isStatic: false, isGetter: false, isSetter: false) =>
    switch (method.body) {
      BlockFunctionBody(:final block) => block.statements,
      _ => const [],
    },
  _ => const [],
};

/// Whether [statement] is the call `super.<name>()`.
bool _isSuperCall(Statement statement, String name) =>
    statement is ExpressionStatement &&
    switch (statement.expression) {
      MethodInvocation(:final target?, :final methodName) =>
        target is SuperExpression && methodName.name == name,
      _ => false,
    };

/// Whether [statement] uses a member of the class it is in with no target
/// or on `this`.
bool _usesTheState(Statement statement) {
  final finder = _StateUseFinder();
  statement.accept(finder);
  return finder.found;
}

/// Finds a use of a member of an instance of the class, with no target or
/// on `this`.
final class _StateUseFinder extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitThisExpression(ThisExpression node) {
    found = true;
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (namesOwnMember(node)) found = true;
  }
}

/// The misplaced call that the violation at [site] covers, with the
/// method it is in.
({ExpressionStatement call, MethodDeclaration method})? _callAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  final call = node?.thisOrAncestorOfType<ExpressionStatement>();
  final method = call?.thisOrAncestorOfType<MethodDeclaration>();
  if (call == null || method == null) return null;
  if (call.offset != site.offset || call.length != site.length) return null;
  return _misplacedCallIn(method) == call ? (call: call, method: method) : null;
}

bool _isMovable(FixSite site) {
  final found = _callAt(site);
  if (found == null) return false;
  final statements = _statementsOf(found.method);
  final edges = LineEdges(site.unit.lineInfo, site.unit.content);
  bool alone(AstNode node) =>
      edges.nothingBefore(node.offset) && edges.nothingFrom(node.end);
  final isDispose = found.method.name.lexeme == _dispose;
  return alone(found.call) &&
      alone(isDispose ? statements.last : statements.first) &&
      !(isDispose && _hasReturn(found.method.body));
}

/// Whether [body] holds a `return` of its own function.
bool _hasReturn(FunctionBody body) {
  final finder = _ReturnFinder();
  body.accept(finder);
  return finder.found;
}

final class _ReturnFinder extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitReturnStatement(ReturnStatement node) {
    found = true;
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}

void _move(FixSite site, DartFileEditBuilder builder) {
  final found = _callAt(site);
  if (found == null) return;
  final lines = site.unit.lineInfo;
  int lineStart(int offset) =>
      lines.getOffsetOfLine(lines.getLocation(offset).lineNumber - 1);
  int nextLineStart(int offset) {
    final line = lines.getLocation(offset).lineNumber;
    return line < lines.lineCount
        ? lines.getOffsetOfLine(line)
        : site.unit.content.length;
  }

  final call = found.call;
  final start = lineStart(call.offset);
  final end = nextLineStart(call.end);
  final text = site.unit.content.substring(start, end);
  final statements = _statementsOf(found.method);
  final at = found.method.name.lexeme == _dispose
      ? nextLineStart(statements.last.end)
      : lineStart(statements.first.offset);
  builder
    ..addSimpleInsertion(at, text.endsWith('\n') ? text : '$text\n')
    ..addDeletion(SourceRange(start, end - start));
}
