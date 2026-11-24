import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/widget_expressions.dart';

/// Reports each `Flexible`, and each `Expanded` or other widget of a class
/// that extends it, that is written as the child of a widget of the Flutter
/// framework that lays out its children itself and is no `Flex`.
///
/// A `Flexible` gives its child to the `Flex` it is a child of, which a
/// `Row` and a `Column` are: anywhere else, laying it out throws. The rule
/// reports one only where its parent is certain, so that it is never wrong:
/// the parent is the widget constructor call whose `child` argument the
/// `Flexible` is, or among whose `children` it is written, also through an
/// `if` or a `for` element and a conditional expression; and the parent is
/// a class of the Flutter framework itself that creates a render object,
/// such as `Padding`, `Center`, `SizedBox`, `Stack` or `Wrap`, or a
/// scrollable of it, such as `ListView` or `SingleChildScrollView`. A
/// widget of a project's own may build a `Row` around its child, and a
/// `Flexible` that a callback, a variable or a function gives is not
/// followed.
///
/// Each violation covers the name of the constructor of the `Flexible`.
final class FlexibleOutsideFlex extends Rule {
  /// Creates the rule.
  const FlexibleOutsideFlex();

  @override
  String get name => 'flexible_outside_flex';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This Flexible is the child of a widget that is no Row, Column or '
      'Flex, so laying it out throws.';

  @override
  String get howToFix =>
      'Make it a child of a Row, a Column or a Flex, or take it away and '
      'keep its child.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final misplaced = <ConstructorName>[];
    unit.unit.accept(_FlexibleVisitor(misplaced));
    return [for (final name in misplaced) violationAt(unit, name)];
  }
}

/// The classes of the Flutter framework whose widgets lay out what they
/// are given, by themselves and by the classes that extend them, though no
/// render object widget of their own holds the child.
const _scrollableClasses = ['ScrollView', 'SingleChildScrollView'];

/// Collects, in source order, the constructor names of the `Flexible`
/// widgets whose parent is a widget of the Flutter framework that is no
/// `Flex`.
final class _FlexibleVisitor extends RecursiveAstVisitor<void> {
  _FlexibleVisitor(this._misplaced);

  final List<ConstructorName> _misplaced;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final widget = widgetClassCreatedBy(node);
    if (widget != null && isOrExtendsFlutterClass(widget, 'Flexible')) {
      final parent = _parentOf(node);
      if (parent != null && _isNoFlex(parent)) {
        _misplaced.add(node.constructorName);
      }
    }
    super.visitInstanceCreationExpression(node);
  }

  /// The class of the widget whose `child` [flexible] is, or among whose
  /// `children` it is written; `null` when that is not certain.
  static InterfaceElement? _parentOf(InstanceCreationExpression flexible) {
    AstNode inner = flexible;
    var outer = flexible.parent;
    while (outer != null && _passesOn(outer, inner)) {
      inner = outer;
      outer = outer.parent;
    }
    if (outer is ListLiteral) {
      inner = outer;
      outer = outer.parent;
      if (outer is! NamedArgument || outer.name.lexeme != 'children') {
        return null;
      }
    } else if (outer is! NamedArgument || outer.name.lexeme != 'child') {
      return null;
    }
    final call = outer.parent?.parent;
    return call is InstanceCreationExpression
        ? widgetClassCreatedBy(call)
        : null;
  }

  /// Whether [outer] gives what [inner] gives as one of its values: a
  /// parenthesis, a branch of a conditional expression, or the element of
  /// an `if` or a `for` element.
  static bool _passesOn(AstNode outer, AstNode inner) => switch (outer) {
    ParenthesizedExpression() => true,
    ConditionalExpression(:final condition) => condition != inner,
    IfElement(:final expression) => expression != inner,
    ForElement(:final body) => body == inner,
    _ => false,
  };

  /// Whether [parent], the class of the widget a `Flexible` is the child
  /// of, is a class of the Flutter framework itself that lays out its
  /// children and is no `Flex`.
  static bool _isNoFlex(InterfaceElement parent) =>
      isDeclaredInFlutter(parent) &&
      !isOrExtendsFlutterClass(parent, 'Flex') &&
      (isOrExtendsFlutterClass(parent, 'RenderObjectWidget') ||
          _scrollableClasses.any(
            (name) => isOrExtendsFlutterClass(parent, name),
          ));
}
