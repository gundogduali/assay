import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports each method of a widget that returns a widget, where a widget
/// class of its own is due.
///
/// Such a method is a method or a getter with a body, not a static one, that
/// a class which extends Flutter's `Widget` or `State` declares, or a mixin
/// on one of them, and whose declared return type is a widget: `Widget`, a
/// subtype of it, or one of them made nullable.
///
/// Not reported are:
///
/// - the method named `build`, which is where the widget is built;
/// - a method that overrides a member of a superclass, a mixin or an
///   interface: its signature is not the class's to choose;
/// - a method that is used as a value somewhere in the file, such as one
///   passed as a builder callback, `itemBuilder: _buildItem`: a callback has
///   to be a function.
///
/// Each violation covers the name of the method.
final class AvoidWidgetReturningMethods extends Rule {
  /// Creates the rule.
  const AvoidWidgetReturningMethods();

  @override
  String get name => 'avoid_widget_returning_methods';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  String get message =>
      'This returns a widget, so it builds a part of the widget around it: '
      'that part is rebuilt with every rebuild of the whole, cannot be const '
      'and has no place of its own in the widget tree.';

  @override
  String get howToFix =>
      'Make that part a widget class of its own, a StatelessWidget whose '
      "'build' returns it, and pass it what it needs.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final usedAsValues = <Element>{};
    unit.unit.accept(_MethodValueCollector(usedAsValues));
    final names = <Token>[];
    unit.unit.accept(_WidgetMethodCollector(usedAsValues, names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects every method that is used as a value: named where it is not
/// called, as in `itemBuilder: _buildItem`.
final class _MethodValueCollector extends RecursiveAstVisitor<void> {
  _MethodValueCollector(this._usedAsValues);

  final Set<Element> _usedAsValues;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final named = node.element?.baseElement;
    if (named is! MethodElement) return;
    final parent = node.parent;
    final isCalled = parent is MethodInvocation && parent.methodName == node;
    if (!isCalled) _usedAsValues.add(named);
  }

  @override
  void visitComment(Comment node) {
    // A documentation comment that names a method does not use it.
  }
}

/// Collects the name of every method that returns a widget where a widget
/// class is due, in source order.
final class _WidgetMethodCollector extends RecursiveAstVisitor<void> {
  _WidgetMethodCollector(this._usedAsValues, this._names);

  /// The methods that are used as values.
  final Set<Element> _usedAsValues;

  final List<Token> _names;

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (_isDueAsWidgetClass(node)) _names.add(node.name);
  }

  bool _isDueAsWidgetClass(MethodDeclaration node) {
    if (node.isStatic || node.name.lexeme == _build) return false;
    final body = node.body;
    if (body is! BlockFunctionBody && body is! ExpressionFunctionBody) {
      return false;
    }
    final method = node.declaredFragment?.element;
    final owner = method?.enclosingElement;
    if (method == null || owner is! InterfaceElement) return false;
    return _isWidget(method.returnType) &&
        (isOrExtendsFlutterClass(owner, 'Widget') ||
            isOrExtendsFlutterClass(owner, 'State')) &&
        !_usedAsValues.contains(method) &&
        !_isOverride(method, owner);
  }

  /// Whether [type] is a widget of Flutter: its `Widget` or a subtype of it.
  static bool _isWidget(DartType type) =>
      type is InterfaceType && isOrExtendsFlutterClass(type.element, 'Widget');

  /// Whether [method] overrides a member of a superclass, a mixin or an
  /// interface of [owner], the type it is declared in.
  static bool _isOverride(ExecutableElement method, InterfaceElement owner) {
    final name = Name.forElement(method);
    return name != null && (owner.getOverridden(name)?.isNotEmpty ?? false);
  }

  static const _build = 'build';
}
