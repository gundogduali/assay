import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/field_parameters.dart';
import 'package:assay/src/rules/library_writes.dart';
import 'package:assay/src/rules/variable_values.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// The collection classes of `dart:core` whose objects a caller can
/// change, by the word for one of them.
const _collections = {'List': 'list', 'Set': 'set', 'Map': 'map'};

/// The views of `dart:collection` and of package:collection that refuse
/// every change, by the collection class each of them views.
const _unmodifiableViews = {
  'UnmodifiableListView': 'List',
  'UnmodifiableSetView': 'Set',
  'UnmodifiableMapView': 'Map',
};

/// The name of the constructor of `List`, `Set` and `Map` that makes a
/// collection no one can change.
const _unmodifiable = 'unmodifiable';

/// Reports a public getter of a public class, mixin, enum or extension
/// type that is typed as a `List`, a `Set` or a `Map` of `dart:core`,
/// nullable or not, and gives back a private field of the same
/// declaration as it is: `List<Item> get items => _items;`. The caller
/// gets the object's own collection and can change it behind the object's
/// back, with `add` or `clear`.
///
/// Left alone: a getter of a private declaration, which only its library
/// can reach; a getter typed `Iterable` or an unmodifiable view, such as
/// `UnmodifiableListView`, and a field that, as far as the rule sees, only
/// ever holds a collection no one can change: a constant, or the result of
/// `List.unmodifiable`, `Set.unmodifiable`, `Map.unmodifiable` or of the
/// constructor of an unmodifiable view, in its declaration, in the
/// initializers of the constructors and in every assignment of the file.
/// A field of the objects of an enum holds constants alone. A field given
/// its value by a parameter of a constructor holds what the caller gave,
/// which may be changed; so does a field that is not final and that
/// another file of its library names.
///
/// A violation covers the name of the getter, and its message names the
/// getter and the field.
final class ExposedMutableCollection extends Rule {
  /// Creates the rule.
  const ExposedMutableCollection();

  @override
  String get name => 'exposed_mutable_collection';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      "This getter hands out the object's own collection, which a caller "
      "can change behind the object's back.";

  @override
  String get howToFix =>
      'Return an unmodifiable copy or view, such as '
      "'List.unmodifiable(_items)' or 'UnmodifiableListView(_items)', or "
      "type the getter as an 'Iterable'.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final exposed = <_Exposure>[];
    unit.unit.accept(_ExposingGetters(exposed));
    if (exposed.isEmpty) return const [];
    final values = _FieldValues.of(unit.unit);
    LibraryWrites? writes;
    bool isNamedElsewhere(FieldElement field) {
      final name = field.name;
      return name != null &&
          (writes ??= LibraryWrites.of(unit)).isMentionedElsewhere(name);
    }

    return [
      for (final exposure in exposed)
        if (!values.holdsOnlyUnmodifiable(exposure.field) ||
            (!exposure.field.isFinal && isNamedElsewhere(exposure.field)))
          saying(
            violationAt(unit, exposure.getter.name),
            message: _messageFor(exposure),
            howToFix: _howToFixFor(exposure),
          ),
    ];
  }

  static String _messageFor(_Exposure exposure) =>
      "'${exposure.getter.name.lexeme}' hands out the ${exposure.kind} "
      "'${exposure.field.displayName}' itself, which a caller can change "
      "behind the object's back.";

  static String _howToFixFor(_Exposure exposure) {
    final field = exposure.field.displayName;
    final getter = exposure.getter.name.lexeme;
    return switch (exposure.kind) {
      'list' =>
        "Return 'List.unmodifiable($field)' or "
            "'UnmodifiableListView($field)', or type '$getter' as an "
            "'Iterable'.",
      'set' =>
        "Return 'Set.unmodifiable($field)' or "
            "'UnmodifiableSetView($field)', or type '$getter' as an "
            "'Iterable'.",
      _ =>
        "Return 'Map.unmodifiable($field)' or "
            "'UnmodifiableMapView($field)'.",
    };
  }
}

/// A public getter that gives back a private field of its own
/// declaration, with the word for the collection the getter is typed as.
typedef _Exposure = ({
  MethodDeclaration getter,
  FieldElement field,
  String kind,
});

/// Collects each public getter typed as a collection of `dart:core` that
/// gives back a private field of its own declaration.
final class _ExposingGetters extends RecursiveAstVisitor<void> {
  _ExposingGetters(this._exposed);

  final List<_Exposure> _exposed;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    _judge(node.body.members, node.declaredFragment?.element);
    super.visitClassDeclaration(node);
  }

  @override
  void visitMixinDeclaration(MixinDeclaration node) {
    _judge(node.body.members, node.declaredFragment?.element);
    super.visitMixinDeclaration(node);
  }

  @override
  void visitEnumDeclaration(EnumDeclaration node) {
    _judge(node.body.members, node.declaredFragment?.element);
    super.visitEnumDeclaration(node);
  }

  @override
  void visitExtensionTypeDeclaration(ExtensionTypeDeclaration node) {
    _judge(node.body.members, node.declaredFragment?.element);
    super.visitExtensionTypeDeclaration(node);
  }

  void _judge(List<ClassMember> members, InstanceElement? owner) {
    final name = owner?.name;
    if (owner == null || name == null || Identifier.isPrivateName(name)) {
      return;
    }
    for (final member in members) {
      if (member is MethodDeclaration &&
          member.isGetter &&
          !Identifier.isPrivateName(member.name.lexeme)) {
        final exposure = _exposureBy(member, owner);
        if (exposure != null) _exposed.add(exposure);
      }
    }
  }

  /// What [getter], a public getter of [owner], hands out: a private field
  /// of [owner] that is no unmodifiable view, where the getter is typed as
  /// a collection of `dart:core` and gives the field back as it is.
  static _Exposure? _exposureBy(
    MethodDeclaration getter,
    InstanceElement owner,
  ) {
    final kind = _collectionKindOf(getter);
    final field = kind == null ? null : _fieldGivenBackBy(getter.body);
    if (kind == null ||
        field == null ||
        !field.isPrivate ||
        field.enclosingElement.baseElement != owner.baseElement ||
        _isUnmodifiableView(field.type)) {
      return null;
    }
    return (getter: getter, field: field, kind: kind);
  }

  /// The word for the collection of `dart:core` that [getter] is typed
  /// as, or `null` where it is typed as anything else.
  static String? _collectionKindOf(MethodDeclaration getter) {
    final type = getter.declaredFragment?.element.returnType;
    if (type is! InterfaceType || !type.element.library.isDartCore) {
      return null;
    }
    return _collections[type.element.name];
  }

  /// The field that [body] gives back as it is and does nothing else, by
  /// its name or through `this`.
  static FieldElement? _fieldGivenBackBy(FunctionBody body) {
    final returned = switch (body) {
      ExpressionFunctionBody(:final expression) => expression,
      BlockFunctionBody(
        block: Block(statements: [ReturnStatement(:final expression?)]),
      ) =>
        expression,
      _ => null,
    };
    final element = switch (returned?.unParenthesized) {
      SimpleIdentifier(:final element) => element,
      PropertyAccess(target: ThisExpression(), :final propertyName) =>
        propertyName.element,
      _ => null,
    };
    return switch (element) {
      GetterElement(:final FieldElement variable, isOriginVariable: true) =>
        variable.baseElement,
      _ => null,
    };
  }
}

/// Whether [type] is an unmodifiable view of `dart:collection` or of
/// package:collection.
bool _isUnmodifiableView(DartType type) =>
    type is InterfaceType && _isUnmodifiableViewClass(type.element);

bool _isUnmodifiableViewClass(InterfaceElement element) {
  final library = element.library.uri;
  return _unmodifiableViews.containsKey(element.name) &&
      (library.toString() == 'dart:collection' ||
          (library.isScheme('package') &&
              library.pathSegments.firstOrNull == 'collection'));
}

/// The values the fields of one file are given, as far as the file shows
/// them.
final class _FieldValues extends RecursiveAstVisitor<void> {
  _FieldValues._();

  /// The values the fields of [unit] are given.
  factory _FieldValues.of(CompilationUnit unit) {
    final values = _FieldValues._();
    unit.accept(values);
    return values;
  }

  /// The values each field is given that the file shows.
  final Map<FieldElement, List<Expression>> _values = {};

  /// The fields given a value the file does not show: by a parameter of a
  /// constructor, or by a compound assignment.
  final Set<FieldElement> _unseen = {};

  /// Whether [field] holds, as far as the file shows, only collections no
  /// one can change: it is given at least one value, and each is one.
  bool holdsOnlyUnmodifiable(FieldElement field) {
    if (_isOfEnumObject(field)) return true;
    final values = _values[field];
    return !_unseen.contains(field) &&
        !_isRepresentation(field) &&
        values != null &&
        values.every(_isUnmodifiable);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final element = node.declaredFragment?.element;
    final initializer = node.initializer;
    if (element is FieldElement && initializer != null) {
      _given(element, initializer);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitConstructorFieldInitializer(ConstructorFieldInitializer node) {
    final element = node.fieldName.element;
    if (element is FieldElement) _given(element, node.expression);
    super.visitConstructorFieldInitializer(node);
  }

  @override
  void visitFieldFormalParameter(FieldFormalParameter node) {
    _givenByCaller(node.declaredFragment?.element);
    super.visitFieldFormalParameter(node);
  }

  @override
  void visitSuperFormalParameter(SuperFormalParameter node) {
    _givenByCaller(node.declaredFragment?.element);
    super.visitSuperFormalParameter(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    if (node.writeElement case SetterElement(:final FieldElement variable)) {
      switch (node.operator.type) {
        case TokenType.EQ || TokenType.QUESTION_QUESTION_EQ:
          _given(variable, node.rightHandSide);
        default:
          _unseen.add(variable.baseElement);
      }
    }
    super.visitAssignmentExpression(node);
  }

  void _given(FieldElement field, Expression value) =>
      (_values[field.baseElement] ??= []).add(value);

  void _givenByCaller(FormalParameterElement? parameter) {
    final field = parameter == null ? null : fieldStoredBy(parameter);
    if (field != null) _unseen.add(field);
  }

  /// Whether [field] is a field of the objects of an enum, each of which
  /// is a constant, and so is every value of its fields.
  static bool _isOfEnumObject(FieldElement field) =>
      !field.isStatic && field.enclosingElement is EnumElement;

  /// Whether [field] is the representation field of an extension type,
  /// whose value every creation of the type gives.
  static bool _isRepresentation(FieldElement field) {
    final owner = field.enclosingElement;
    return owner is ExtensionTypeElement &&
        owner.representation.baseElement == field;
  }
}

/// Whether [value] is a collection no one can change: a constant, the
/// result of an `unmodifiable` constructor of `List`, `Set` or `Map` or of
/// the constructor of an unmodifiable view, or a choice between two such.
bool _isUnmodifiable(Expression value) => switch (value.unParenthesized) {
  TypedLiteral(:final isConst) => isConst,
  InstanceCreationExpression(:final isConst) when isConst => true,
  final InstanceCreationExpression creation => _createsUnmodifiable(creation),
  ConditionalExpression(:final thenExpression, :final elseExpression) =>
    _isUnmodifiable(thenExpression) && _isUnmodifiable(elseExpression),
  final other => variableReadBy(other)?.isConst ?? false,
};

bool _createsUnmodifiable(InstanceCreationExpression creation) {
  final constructor = creation.constructorName.element;
  if (constructor == null) return false;
  final owner = constructor.enclosingElement;
  return (owner.library.isDartCore &&
          _collections.containsKey(owner.name) &&
          constructor.name == _unmodifiable) ||
      _isUnmodifiableViewClass(owner);
}
