import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports a constructor that only the library of its class can call,
/// that could be `const` but is not, and that a call in the same file
/// gives constants only: a constructor with a private name, or any
/// constructor of a private class.
///
/// Without `const` on the constructor no caller can make a constant of
/// the class, and equal values are separate objects. Only the class can
/// add it. On a constructor that code outside the library can call,
/// `const` is also a promise to those callers that the class stays
/// constant, which only its writer can make; such a constructor is not
/// reported. Every call of a library-private constructor is in its
/// library, and where none in the file could be `const`, because each
/// passes a value made as the program runs, `const` on the constructor
/// would change no call, and it is not reported either.
///
/// Reported only where `const` compiles: a generative constructor of a
/// class, without a body, every initializer of which gives a field a
/// parameter or a constant; every instance field of the class is `final`
/// and not `late`, and starts as a constant if it has an initializer; no
/// mixin of the class has an instance field; and the constructor of the
/// superclass it calls, or the one it redirects to, is `const`, given
/// parameters and constants only. A constructor with an `assert` is not
/// reported, nor the constructor without parameters of a class that holds
/// static members only, which is there so that nothing makes an instance. Nor is a class that is `@immutable`, or extends or
/// implements one that is, a Flutter widget among them: there the SDK's
/// lint `prefer_const_constructors_in_immutables` asks the same.
///
/// A violation covers the name of the constructor. Its fix writes `const`
/// before it; a constructor that has `const` creates the objects it did
/// before wherever it is called without `const`.
final class ConstructorCouldBeConst extends Rule {
  /// Creates the rule.
  const ConstructorCouldBeConst();

  @override
  String get name => 'constructor_could_be_const';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'This constructor could be const, which lets callers make constants '
      'of the class; only the class itself can say so.';

  @override
  String get howToFix => "Write 'const' before the constructor.";

  @override
  RuleFix get fix => const RuleFix(description: "Add 'const'", write: _add);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final constructors = <ConstructorDeclaration>[];
    final calledWithConstants = <ConstructorElement>{};
    unit.unit.accept(_ConstCapable(constructors, calledWithConstants));
    final called = constructors.where(
      (constructor) =>
          calledWithConstants.contains(constructor.declaredFragment?.element),
    );
    return [
      for (final constructor in called)
        if (_nameOf(constructor) case (final first, final last))
          violationBetween(unit, first, last),
    ];
  }
}

/// The first and the last token of the name of [constructor]: its class
/// name, with the name after the period of a named one.
(SyntacticEntity, SyntacticEntity)? _nameOf(
  ConstructorDeclaration constructor,
) {
  final type = constructor.typeName;
  final name = constructor.name;
  return switch ((type, name)) {
    (final type?, final name?) => (type, name),
    (final type?, null) => (type, type),
    (null, final name?) => (name, name),
    (null, null) => null,
  };
}

/// Collects each library-private constructor that could be `const`, and
/// each constructor that a call gives constants only.
final class _ConstCapable extends RecursiveAstVisitor<void> {
  _ConstCapable(this._constructors, this._calledWithConstants);

  final List<ConstructorDeclaration> _constructors;
  final Set<ConstructorElement> _calledWithConstants;

  @override
  void visitConstructorDeclaration(ConstructorDeclaration node) {
    if (_couldBeConst(node)) _constructors.add(node);
    super.visitConstructorDeclaration(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final called = node.constructorName.element?.baseElement;
    if (called != null &&
        node.argumentList.arguments.every(
          (argument) => _isConstant(argument.argumentExpression),
        )) {
      _calledWithConstants.add(called);
    }
    super.visitInstanceCreationExpression(node);
  }
}

/// Whether [node] is a constructor that only its library can call and
/// that compiles with `const`.
bool _couldBeConst(ConstructorDeclaration node) {
  final constructor = node.declaredFragment?.element;
  final owner = constructor?.enclosingElement;
  final declaration = node.thisOrAncestorOfType<ClassDeclaration>();
  if (constructor == null || owner is! ClassElement || declaration == null) {
    return false;
  }
  return _isPrivateBodilessGenerative(node, constructor, owner) &&
      !_onlyForbidsInstances(node, declaration) &&
      !_isImmutable(owner) &&
      _fieldsAllowConst(declaration) &&
      _mixinsHoldNoFields(owner) &&
      _initializersAllowConst(node, owner);
}

/// Whether [node], the declaration of [constructor] of [owner], is a
/// generative constructor without `const`, `external` or a body, that
/// only the library can call.
bool _isPrivateBodilessGenerative(
  ConstructorDeclaration node,
  ConstructorElement constructor,
  ClassElement owner,
) =>
    constructor.isGenerative &&
    !constructor.isConst &&
    node.externalKeyword == null &&
    node.augmentKeyword == null &&
    node.body is EmptyFunctionBody &&
    (constructor.isPrivate || owner.isPrivate);

/// Whether [node] is a constructor without parameters or initializers of
/// a class all of whose other members are static: the constructor that a
/// holder of static members declares so that nothing makes an instance of
/// it, for which `const` would mean nothing.
bool _onlyForbidsInstances(
  ConstructorDeclaration node,
  ClassDeclaration declaration,
) =>
    node.parameters.parameters.isEmpty &&
    node.initializers.isEmpty &&
    declaration.body.members.every(
      (member) => switch (member) {
        ConstructorDeclaration() => true,
        FieldDeclaration(:final isStatic) ||
        MethodDeclaration(:final isStatic) => isStatic,
        PrimaryConstructorBody() => false,
      },
    );

/// Whether [owner], or a type it extends or implements, is `@immutable`
/// or a Flutter widget.
bool _isImmutable(ClassElement owner) =>
    isFlutterWidget(owner.thisType) ||
    [owner, for (final supertype in owner.allSupertypes) supertype.element].any(
      (type) =>
          type.metadata.annotations.any((annotation) => annotation.isImmutable),
    );

/// Whether every instance field of [declaration] is `final`, not `late`,
/// and starts as a constant if it has an initializer.
bool _fieldsAllowConst(ClassDeclaration declaration) =>
    declaration.body.members.every(
      (member) =>
          member is! FieldDeclaration ||
          member.isStatic ||
          _fieldAllowsConst(member),
    );

/// Whether [member], a declaration of instance fields, allows `const`.
bool _fieldAllowsConst(FieldDeclaration member) {
  final fields = member.fields;
  return fields.isFinal &&
      !fields.isLate &&
      member.externalKeyword == null &&
      member.abstractKeyword == null &&
      fields.variables.every(
        (field) => switch (field.initializer) {
          null => true,
          final initializer => _isConstant(initializer),
        },
      );
}

/// Whether no mixin that [owner] applies declares an instance field.
bool _mixinsHoldNoFields(ClassElement owner) => owner.mixins.every(
  (mixin) => mixin.element.fields.every(
    (field) => field.isStatic || !field.isOriginDeclaration,
  ),
);

/// Whether every initializer of [node], a constructor of [owner], and the
/// constructor it calls allow `const`.
bool _initializersAllowConst(ConstructorDeclaration node, ClassElement owner) {
  final initializers = node.initializers;
  if (!initializers.every(_initializerAllowsConst)) return false;
  final callsAnother = initializers.any(
    (initializer) =>
        initializer is SuperConstructorInvocation ||
        initializer is RedirectingConstructorInvocation,
  );
  return callsAnother ||
      (owner.supertype?.element.unnamedConstructor?.isConst ?? false);
}

/// Whether [initializer] allows its constructor to be `const`.
bool _initializerAllowsConst(ConstructorInitializer initializer) =>
    switch (initializer) {
      ConstructorFieldInitializer(:final expression) => _isConstantOrParameter(
        expression,
      ),
      SuperConstructorInvocation(:final element, :final argumentList) ||
      RedirectingConstructorInvocation(
        :final element,
        :final argumentList,
      ) => (element?.isConst ?? false) && _argumentsAllowConst(argumentList),
      AssertInitializer() => false,
    };

/// Whether every argument of [arguments] is a parameter or a constant.
bool _argumentsAllowConst(ArgumentList arguments) => arguments.arguments.every(
  (argument) => _isConstantOrParameter(argument.argumentExpression),
);

/// Whether [expression] reads a parameter or is a constant.
bool _isConstantOrParameter(Expression expression) {
  final value = expression.unParenthesized;
  return (value is SimpleIdentifier &&
          value.element is FormalParameterElement) ||
      _isConstant(value);
}

/// Whether [expression] is a constant expression whose value is known.
bool _isConstant(Expression expression) {
  final result = expression.computeConstantValue();
  return result != null && result.value != null && result.diagnostics.isEmpty;
}

void _add(FixSite site, DartFileEditBuilder builder) {
  final node = site.unit.unit
      .nodeCovering(offset: site.offset)
      ?.thisOrAncestorOfType<ConstructorDeclaration>();
  if (node != null && node.constKeyword == null) {
    builder.addSimpleInsertion(
      node.firstTokenAfterCommentAndMetadata.offset,
      'const ',
    );
  }
}
