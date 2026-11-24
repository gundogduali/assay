import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/field_parameters.dart';

/// Reports a getter that overrides a field of a superclass to which a
/// constructor of its own class passes a value: the value is stored in the
/// field and nothing reads it, since every read of the name, the
/// superclass's own included, runs the getter.
///
/// ```dart
/// class Child extends Base {
///   Child(super.value);
///
///   @override
///   int get value => 0;
/// }
/// ```
///
/// A value counts as passed where a constructor of the class has a super
/// parameter, or gives the super constructor an argument, that ends at a
/// field formal parameter of that field, through any chain of super
/// parameters. An argument that is a constant written in the class, a
/// literal, a `const` value or the name of a constant, does not count: it
/// fills a parameter the superclass requires (`super(-1)`, or a `const`
/// placeholder). Silent where the class reads the field through `super`
/// anywhere (`int get value => super.value * 2` reads it), where the getter
/// is abstract, and where the overridden member is a getter written as one
/// rather than a field. A field that overrides a field is the SDK lint
/// `overridden_fields`.
///
/// A violation covers the name of the getter.
final class GetterHidesSuperField extends Rule {
  /// Creates the rule.
  const GetterHidesSuperField();

  @override
  String get name => 'getter_hides_super_field';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This getter overrides a field to which a constructor of the class '
      'passes a value, so the value is stored and never read.';

  @override
  String get howToFix =>
      "Read the field through 'super', or stop passing a value to it.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <Token>[];
    unit.unit.accept(_HidingGetters(unit.libraryElement, names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects the name of each getter that hides a field its class passes a
/// value to.
final class _HidingGetters extends RecursiveAstVisitor<void> {
  _HidingGetters(this._library, this._names);

  final LibraryElement _library;
  final List<Token> _names;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final owner = node.declaredFragment?.element;
    if (owner == null) return;
    final members = node.body.members;
    final passed = _fieldsPassedToSuper(members);
    if (passed.isEmpty) return;
    final readThroughSuper = _namesReadThroughSuper(node);
    for (final member in members) {
      if (member is MethodDeclaration &&
          _isConcreteGetter(member) &&
          !readThroughSuper.contains(member.name.lexeme) &&
          passed.contains(_fieldOverriddenBy(owner, member))) {
        _names.add(member.name);
      }
    }
  }

  static bool _isConcreteGetter(MethodDeclaration member) =>
      member.isGetter && !member.isStatic && member.body is! EmptyFunctionBody;

  /// The field declared as one in a superclass of [owner] that the getter
  /// [member] overrides, or `null`.
  FieldElement? _fieldOverriddenBy(
    InterfaceElement owner,
    MethodDeclaration member,
  ) {
    final inherited = owner.thisType.lookUpGetter(
      member.name.lexeme,
      _library,
      concrete: true,
      inherited: true,
    );
    return switch (inherited?.variable) {
      final FieldElement field when field.isOriginDeclaration =>
        field.baseElement,
      _ => null,
    };
  }

  /// The fields of superclasses to which a constructor among [members]
  /// passes a value.
  static Set<FieldElement> _fieldsPassedToSuper(List<ClassMember> members) {
    final fields = <FieldElement>{};
    for (final constructor in members.whereType<ConstructorDeclaration>()) {
      for (final parameter in constructor.parameters.parameters) {
        if (parameter.declaredFragment?.element
            case final SuperFormalParameterElement element) {
          fields.addAll({?fieldStoredBy(element)});
        }
      }
      for (final invocation
          in constructor.initializers.whereType<SuperConstructorInvocation>()) {
        fields.addAll(_fieldsGivenBy(invocation));
      }
    }
    return fields;
  }

  /// The fields to which [invocation] gives a value that is no constant.
  static Iterable<FieldElement> _fieldsGivenBy(
    SuperConstructorInvocation invocation,
  ) => [
    for (final argument in invocation.argumentList.arguments)
      if (argument.correspondingParameter case final parameter?
          when !_isConstant(argument.argumentExpression))
        ?fieldStoredBy(parameter),
  ];

  /// Whether [value] is a constant written in the class itself: a literal,
  /// a `const` creation or collection, or a name of a constant. A class
  /// that hands its superclass such a value only fills a parameter the
  /// superclass requires.
  static bool _isConstant(Expression value) => switch (value.unParenthesized) {
    TypedLiteral(:final isConst) => isConst,
    StringInterpolation() => false,
    Literal() => true,
    PrefixExpression(:final operand) => _isConstant(operand),
    InstanceCreationExpression(:final isConst) => isConst,
    Identifier(:final element) => switch (element) {
      PropertyAccessorElement(:final variable) => variable.isConst,
      _ => false,
    },
    _ => false,
  };

  /// The names that [node] reads through `super`.
  static Set<String> _namesReadThroughSuper(ClassDeclaration node) {
    final names = <String>{};
    node.accept(_SuperReads(names));
    return names;
  }
}

/// Collects each name read through `super` in the nodes it visits.
final class _SuperReads extends RecursiveAstVisitor<void> {
  _SuperReads(this._names);

  final Set<String> _names;

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.target is SuperExpression) _names.add(node.propertyName.name);
    super.visitPropertyAccess(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target is SuperExpression) _names.add(node.methodName.name);
    super.visitMethodInvocation(node);
  }
}
