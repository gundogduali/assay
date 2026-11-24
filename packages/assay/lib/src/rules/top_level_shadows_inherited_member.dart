import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a name, inside the code of an instance, that refers to a
/// top-level declaration although the object has an inherited member of
/// that name.
///
/// ```dart
/// int size = 1;
///
/// class Sized {
///   int get size => 2;
/// }
///
/// class Reader extends Sized {
///   int read() => size; // 1: the top-level variable
/// }
/// ```
///
/// An inherited member is not in the scope of a class body, a declaration
/// of the library or of an import is: the name means the top-level
/// declaration, and only `this.size` reaches the member. A class that
/// declares the member itself is never reported, since there the name
/// means the member. In the body of an extension the members of the
/// extended type are in the same place, and are looked at as well.
///
/// Only a name without a target is looked at, in an instance method, getter
/// or setter, a constructor body, or the initializer of a `late` instance
/// field: where `this` exists. A top-level variable, getter, setter or
/// function counts; a read or a call is matched with an inherited getter or
/// method, a write with an inherited setter. A call with arguments that the
/// inherited method cannot take, `shuffle(this, start, end)` beside the
/// `shuffle([random])` of a list, means the top-level function on purpose. A private member of another
/// library is out of reach, and a name in a comment refers to nothing.
///
/// A violation covers the name.
final class TopLevelShadowsInheritedMember extends Rule {
  /// Creates the rule.
  const TopLevelShadowsInheritedMember();

  @override
  String get name => 'top_level_shadows_inherited_member';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This name refers to a top-level declaration, not to the inherited '
      "member of the same name: only 'this.' reaches that member here.";

  @override
  String get howToFix =>
      "Write 'this.' before the name for the member, or rename one of the "
      'two.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final names = <SimpleIdentifier>[];
    unit.unit.accept(_ShadowingNames(unit.libraryElement, names));
    return [for (final name in names) violationAt(unit, name)];
  }
}

/// Collects each name that refers to a top-level declaration where an
/// inherited member has that name.
final class _ShadowingNames extends RecursiveAstVisitor<void> {
  _ShadowingNames(this._library, this._names);

  final LibraryElement _library;
  final List<SimpleIdentifier> _names;

  /// The element whose interface `this` has where the visit is, or `null`
  /// outside the code of an instance.
  InterfaceElement? _self;

  @override
  void visitClassDeclaration(ClassDeclaration node) =>
      _within(node.declaredFragment?.element, () => node.visitChildren(this));

  @override
  void visitMixinDeclaration(MixinDeclaration node) =>
      _within(node.declaredFragment?.element, () => node.visitChildren(this));

  @override
  void visitEnumDeclaration(EnumDeclaration node) =>
      _within(node.declaredFragment?.element, () => node.visitChildren(this));

  @override
  void visitExtensionDeclaration(ExtensionDeclaration node) {
    final extended = node.declaredFragment?.element.extendedType;
    _within(
      extended is InterfaceType ? extended.element : null,
      () => node.visitChildren(this),
    );
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (!node.isStatic) node.body.accept(this);
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) =>
      node.body.accept(this);

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    if (!node.isStatic && node.fields.isLate) node.fields.accept(this);
  }

  @override
  void visitComment(Comment node) {}

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final self = _self;
    if (self != null &&
        _isTopLevel(node.element ?? _writtenBy(node)) &&
        !_hasTarget(node)) {
      if (_isInherited(self, node)) _names.add(node);
    }
  }

  /// Visits what [visit] visits with [self] as the interface of `this`.
  void _within(InterfaceElement? self, void Function() visit) {
    final outer = _self;
    _self = self;
    try {
      visit();
    } finally {
      _self = outer;
    }
  }

  /// Whether [self] has a member that [node], written as `this.` and the
  /// name, would reach. A call whose arguments the member cannot take is
  /// meant for the top-level function and does not count.
  bool _isInherited(InterfaceElement self, SimpleIdentifier node) {
    Name named(String name) => Name.forLibrary(_library, name);
    if (node.inGetterContext()) {
      final member = self.getInterfaceMember(named(node.name));
      if (member != null && _takes(member, node)) return true;
    }
    return node.inSetterContext() &&
        self.getInterfaceMember(named('${node.name}=')) != null;
  }

  /// Whether [member] takes the arguments of the call that [node] names,
  /// or [node] names no call.
  static bool _takes(ExecutableElement member, SimpleIdentifier node) {
    final call = node.parent;
    if (member is! MethodElement ||
        call is! MethodInvocation ||
        call.methodName != node) {
      return true;
    }
    final parameters = member.formalParameters;
    final arguments = call.argumentList.arguments;
    final named = {
      for (final parameter in parameters)
        if (parameter.isNamed) parameter.name,
    };
    final positional = arguments
        .where((argument) => argument is! NamedArgument)
        .length;
    return positional <=
            parameters.where((parameter) => parameter.isPositional).length &&
        arguments.whereType<NamedArgument>().every(
          (argument) => named.contains(argument.name.lexeme),
        );
  }

  /// The element that [node] writes, where it is the target of an
  /// assignment, an increment or a decrement.
  static Element? _writtenBy(SimpleIdentifier node) => switch (node.parent) {
    final AssignmentExpression parent when parent.leftHandSide == node =>
      parent.writeElement,
    final PrefixExpression parent => parent.writeElement,
    final PostfixExpression parent => parent.writeElement,
    _ => null,
  };

  static bool _isTopLevel(Element? element) => switch (element) {
    TopLevelFunctionElement() => true,
    PropertyAccessorElement(:final variable) =>
      variable is TopLevelVariableElement,
    _ => false,
  };

  static bool _hasTarget(SimpleIdentifier node) => switch (node.parent) {
    PrefixedIdentifier(:final identifier) => identifier == node,
    PropertyAccess(:final propertyName) => propertyName == node,
    MethodInvocation(:final methodName, :final target) =>
      methodName == node && target != null,
    _ => false,
  };
}
