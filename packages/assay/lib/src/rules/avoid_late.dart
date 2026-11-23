import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports each `late` variable that has no initializer.
///
/// A variable is a top-level variable, a field, static or not, or a local
/// variable. One declaration can declare several: each of them that has no
/// initializer is a violation of its own, and one that has an initializer is
/// none.
///
/// A field of a `State` of the Flutter framework, of the class itself or of
/// a subclass of it in the project, is not reported when the `initState` of
/// its class assigns it unconditionally: an assignment to the field is a
/// statement of its own directly in the body of a synchronous `initState`,
/// and no statement before it can return. Flutter calls `initState` once,
/// before anything else of the state runs. An assignment in a method that
/// `initState` calls does not count.
///
/// With [allowFinal], a `late final` variable with no initializer is not
/// reported: it can be assigned only once.
///
/// Each violation covers the name of the variable.
final class AvoidLate extends Rule {
  /// Creates the rule.
  const AvoidLate();

  /// The rule parameter that allows a `late final` variable with no
  /// initializer.
  static const allowFinal = BoolRuleParameter(
    name: 'allow_final',
    defaultValue: false,
    description:
        'Whether a late final variable with no initializer is allowed.',
  );

  @override
  String get name => 'avoid_late';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      "This 'late' variable has no initializer: nothing checks before run "
      'time that it is assigned before it is read.';

  @override
  String get howToFix =>
      'Give the variable its value where it is declared or in the '
      'constructor, or make it nullable and handle null where it is read.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([allowFinal]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    unit.unit.accept(
      _LateCollector(names, allowFinal: parameters.valueOf(allowFinal)),
    );
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of every `late` variable that has no initializer, in
/// source order, leaving out the fields of a `State` that its `initState`
/// assigns unconditionally.
final class _LateCollector extends RecursiveAstVisitor<void> {
  _LateCollector(this._names, {required this.allowFinal});

  final List<Token> _names;

  /// Whether a `late final` variable with no initializer is left out.
  final bool allowFinal;

  /// The fields of the class being visited that its `initState` assigns
  /// unconditionally; empty outside a class.
  Set<FieldElement> _assignedInInitState = const {};

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    _assignedInInitState = _fieldsAssignedInInitState(node);
    super.visitClassDeclaration(node);
    _assignedInInitState = const {};
  }

  @override
  void visitVariableDeclarationList(VariableDeclarationList node) {
    if (node.isLate && !(allowFinal && node.isFinal)) {
      for (final variable in node.variables) {
        if (variable.equals == null &&
            !_assignedInInitState.contains(
              variable.declaredFragment?.element,
            )) {
          _names.add(variable.name);
        }
      }
    }
    super.visitVariableDeclarationList(node);
  }
}

/// The fields of an instance that the `initState` of the class [node]
/// assigns unconditionally: each that a statement directly in the body of
/// the method assigns, before any statement that can return. Empty when the
/// class is no `State` of the Flutter framework, or its `initState` is not
/// its own, has no block body or is asynchronous.
Set<FieldElement> _fieldsAssignedInInitState(ClassDeclaration node) {
  final element = node.declaredFragment?.element;
  if (element == null || !isOrExtendsFlutterClass(element, 'State')) {
    return const {};
  }
  final body = node.body.members
      .whereType<MethodDeclaration>()
      .where(_isInitState)
      .firstOrNull
      ?.body;
  if (body is! BlockFunctionBody || body.isAsynchronous || body.isGenerator) {
    return const {};
  }
  final fields = <FieldElement>{};
  for (final statement in body.block.statements) {
    if (_ReturnFinder.canReturn(statement)) break;
    if (statement is ExpressionStatement) {
      _addAssignedFields(statement.expression, fields);
    }
  }
  return fields;
}

/// Whether [method] is a method named `initState` of an instance, and no
/// getter or setter.
bool _isInitState(MethodDeclaration method) =>
    method.name.lexeme == 'initState' &&
    !method.isStatic &&
    !method.isGetter &&
    !method.isSetter;

/// Adds to [fields] each field of an instance that [expression] assigns
/// with `=`, written as a bare name or as a name on `this`: the expression
/// itself, and an assignment that is its assigned value, as in
/// `_first = _second = value`.
void _addAssignedFields(Expression expression, Set<FieldElement> fields) {
  var current = expression.unParenthesized;
  while (current is AssignmentExpression &&
      current.operator.type == TokenType.EQ) {
    final field = _ownFieldWrittenBy(current);
    if (field != null) fields.add(field);
    current = current.rightHandSide.unParenthesized;
  }
}

/// The field of an instance that [assignment] writes, when its left-hand
/// side is a bare name or a name on `this`; `null` otherwise.
FieldElement? _ownFieldWrittenBy(AssignmentExpression assignment) {
  final isOwnName = switch (assignment.leftHandSide) {
    SimpleIdentifier() => true,
    PropertyAccess(:final target?) => target is ThisExpression,
    _ => false,
  };
  if (!isOwnName) return null;
  final field = switch (assignment.writeElement?.baseElement) {
    final FieldElement field => field,
    PropertyAccessorElement(:final FieldElement variable) => variable,
    _ => null,
  };
  return field == null || field.isStatic ? null : field;
}

/// Finds a `return` statement in a statement, outside the closures and the
/// local functions it declares.
final class _ReturnFinder extends RecursiveAstVisitor<void> {
  bool _found = false;

  /// Whether [statement] is or holds a `return` of the function it is in.
  static bool canReturn(Statement statement) {
    final finder = _ReturnFinder();
    statement.accept(finder);
    return finder._found;
  }

  @override
  void visitReturnStatement(ReturnStatement node) => _found = true;

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
