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
import 'package:assay/src/rules/test_side.dart';

/// The maps of the SDK that find a key by its `==`, by their library.
const _hashedMaps = {
  'dart:core': {'Map'},
  'dart:collection': {'HashMap', 'LinkedHashMap'},
};

/// Reports a map whose keys are collections: `Map<List<int>, String>`,
/// `{[1, 2]: 'a'}`.
///
/// A list, a set, a map or an iterable of the SDK is equal only to itself,
/// so a key built anew with the same contents never finds its entry:
/// `labels[[1, 2]]` is null whatever `labels` holds.
///
/// It is reported where the type is written: as the key type argument of a
/// `Map`, a `HashMap` or a `LinkedHashMap`, in a type annotation, in the
/// type arguments of a map literal or of a call of a constructor of them.
/// A map literal without type arguments whose inferred key type is a
/// collection is reported at its first key, unless it holds nothing, or
/// initializes a variable, is assigned to one or is returned from a
/// function whose written type already says so, where that type is
/// reported. The uses of a declaration are not reported again.
///
/// A collection is a value of a class of the SDK that is an `Iterable` or a
/// `Map`; a type of a package that may well define an `==` that compares
/// the contents is left alone, and so are a type parameter, `Object`,
/// `dynamic` and a record, which compares its fields. The element type of
/// a set is not asked: a set of sets is a set of distinct objects as often
/// as it is a mistake.
///
/// A map that compares by identity on purpose or by a function of its own
/// is left alone: one made by an `identity` constructor or given `equals:`,
/// a `SplayTreeMap`. The type written for a variable, a field or a
/// parameter is left alone where the file gives it a value that is neither
/// a map literal nor a map of the SDK made by its `==`, such as a map of a
/// package, a value of a parameter of a constructor, or the result of a
/// call, which may compare otherwise. So are a type written to test or cast
/// a value, a type that a class extends, implements or mixes in, or that a
/// mixin or an extension is on, a map literal passed as an argument, which the callee may copy into a map of
/// its own, and the whole test side of a project.
///
/// A violation covers the written key type, or the first key of the
/// literal.
final class CollectionAsMapKey extends Rule {
  /// Creates the rule.
  const CollectionAsMapKey();

  @override
  String get name => 'collection_as_map_key';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'A collection is equal only to itself, so a key of this type built '
      'anew with the same contents never finds its entry.';

  @override
  String get howToFix =>
      'Key by a record or another value that compares by its contents, or '
      "give the map an 'equals' and a 'hashCode' function.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final found = <AstNode>[];
    unit.unit.accept(_CollectionKeys(found, _GivenValues.of(unit.unit)));
    return [for (final node in found) violationAt(unit, node)];
  }
}

/// Collects each written key type of a map that is a collection, and the
/// first key of each map literal without type arguments that infers one.
final class _CollectionKeys extends RecursiveAstVisitor<void> {
  _CollectionKeys(this._found, this._given);

  final List<AstNode> _found;
  final _GivenValues _given;

  @override
  void visitNamedType(NamedType node) {
    final key = node.typeArguments?.arguments.firstOrNull;
    if (key != null &&
        _isHashedMap(node.element) &&
        _isCollection(key.type) &&
        !_comparesOtherwise(node) &&
        !_isLeftAloneWhere(node)) {
      _found.add(key);
    }
    super.visitNamedType(node);
  }

  @override
  void visitSetOrMapLiteral(SetOrMapLiteral node) {
    if (node.isMap && !_isPassed(node)) _judgeMapLiteral(node);
    super.visitSetOrMapLiteral(node);
  }

  void _judgeMapLiteral(SetOrMapLiteral node) {
    final written = node.typeArguments?.arguments.firstOrNull;
    if (written != null) {
      if (_isCollection(written.type)) _found.add(written);
    } else if (node.elements.isNotEmpty &&
        _isCollection(_keyTypeOf(node.staticType)) &&
        !_isTypedByItsPlace(node)) {
      _found.add(_firstKeyOf(node));
    }
  }

  /// Whether the map of the written type [node] compares its keys
  /// otherwise than by their `==`, as far as the file shows: [node] names
  /// the class of a creation that says so, or is the type of a variable, a
  /// field or a parameter that the file gives such a value.
  bool _comparesOtherwise(NamedType node) => switch (node.parent) {
    ConstructorName(parent: final InstanceCreationExpression creation) =>
      _comparesByOwnMeans(creation),
    VariableDeclarationList(:final variables) => _given.mayCompareOtherwise([
      for (final variable in variables) variable.declaredFragment?.element,
    ]),
    FormalParameter(:final declaredFragment) => _given.mayCompareOtherwise([
      declaredFragment?.element,
    ]),
    _ => false,
  };
}

/// Whether [node], a written map type, stands where no map is made: in a
/// test or a cast of a value, in what a class, a mixin or an enum extends,
/// implements, mixes in or is on, or as the type an extension is on.
bool _isLeftAloneWhere(NamedType node) => switch (node.parent) {
  IsExpression() || AsExpression() => true,
  ExtendsClause() || ImplementsClause() || WithClause() => true,
  MixinOnClause() || ExtensionOnClause() => true,
  _ => false,
};

/// Whether [element] is a map class of the SDK that finds a key by its
/// `==`.
bool _isHashedMap(Element? element) {
  if (element is! ClassElement) return false;
  final library = element.library.uri.toString();
  return _hashedMaps[library]?.contains(element.name) ?? false;
}

/// Whether [type] is a collection of the SDK: a class of a Dart library
/// that is an `Iterable` or a `Map`, which is equal only to itself.
bool _isCollection(DartType? type) {
  if (type is! InterfaceType || !type.element.library.isInSdk) return false;
  return type.isDartCoreIterable ||
      type.isDartCoreMap ||
      type.allSupertypes.any(
        (supertype) => supertype.isDartCoreIterable || supertype.isDartCoreMap,
      );
}

/// The key type of [type] where it is a map of `dart:core`, a supertype
/// of the maps of `dart:collection`; `null` for any other type.
DartType? _keyTypeOf(DartType? type) =>
    type is InterfaceType && type.isDartCoreMap
    ? type.typeArguments.first
    : null;

/// Whether [creation] makes a map that compares its keys otherwise than by
/// their `==`: by identity, by a function it is given, or by an order.
bool _comparesByOwnMeans(InstanceCreationExpression creation) {
  final constructor = creation.constructorName;
  final made = creation.staticType?.element?.name;
  return constructor.name?.name == 'identity' ||
      made == 'SplayTreeMap' ||
      creation.argumentList.arguments.any(
        (argument) =>
            argument is NamedArgument && argument.name.lexeme == 'equals',
      );
}

/// Whether [value] is a map that finds its keys by their `==`, as far as
/// its words say: a map literal, or a map of the SDK made by a constructor
/// that compares by nothing of its own, also as the target of a cascade.
bool _findsKeysByEquality(Expression value) => switch (value.unParenthesized) {
  SetOrMapLiteral() => true,
  final InstanceCreationExpression creation =>
    _isHashedMap(creation.constructorName.type.element) &&
        !_comparesByOwnMeans(creation),
  CascadeExpression(:final target) => _findsKeysByEquality(target),
  _ => false,
};

/// [node] with the parentheses around it.
AstNode _withParentheses(Expression node) {
  AstNode outer = node;
  for (
    var parent = outer.parent;
    parent is ParenthesizedExpression;
    parent = parent.parent
  ) {
    outer = parent;
  }
  return outer;
}

/// Whether [literal] is passed as an argument.
bool _isPassed(SetOrMapLiteral literal) =>
    switch (_withParentheses(literal).parent) {
      ArgumentList() || NamedArgument() => true,
      _ => false,
    };

/// Whether the type of [literal] is written where it stands: it initializes
/// a variable of a written type, it is assigned to a variable whose type
/// has a collection as its key, or a function of a written return type
/// returns it.
bool _isTypedByItsPlace(SetOrMapLiteral literal) {
  final outer = _withParentheses(literal);
  return switch (outer.parent) {
    VariableDeclaration(parent: VariableDeclarationList(:final type)) =>
      type != null,
    AssignmentExpression(:final rightHandSide, :final writeType)
        when rightHandSide == outer =>
      _isCollection(_keyTypeOf(writeType)),
    final ReturnStatement statement => _hasWrittenReturnType(statement),
    final ExpressionFunctionBody body => _hasWrittenReturnType(body),
    _ => false,
  };
}

/// What a violation at [literal] covers: its first key, or its first
/// element where that is no entry.
AstNode _firstKeyOf(SetOrMapLiteral literal) =>
    switch (literal.elements.first) {
      MapLiteralEntry(:final key) => key,
      final element => element,
    };

/// Whether the function that [node], a return, belongs to has a written
/// return type.
bool _hasWrittenReturnType(AstNode node) {
  final function = node.thisOrAncestorMatching(
    (ancestor) =>
        ancestor is FunctionExpression || ancestor is MethodDeclaration,
  );
  return switch (function) {
    MethodDeclaration(:final returnType) => returnType != null,
    FunctionExpression(parent: FunctionDeclaration(:final returnType)) =>
      returnType != null,
    _ => false,
  };
}

/// The values the variables, the fields and the parameters of one file
/// are given, as far as the file shows them.
final class _GivenValues extends RecursiveAstVisitor<void> {
  _GivenValues._();

  /// The values the variables, fields and parameters of [unit] are given.
  factory _GivenValues.of(CompilationUnit unit) {
    final values = _GivenValues._();
    unit.accept(values);
    return values;
  }

  /// The values each variable, field or parameter is given in the file.
  final Map<Element, List<Expression>> _values = {};

  /// The fields given a value the file does not show: by a parameter of a
  /// constructor, or by a compound assignment.
  final Set<Element> _unseen = {};

  /// Whether one of [elements] is given a value that may compare its keys
  /// otherwise than by their `==`: a value the file does not show, or one
  /// that is no map literal and no map of the SDK made by its `==`.
  bool mayCompareOtherwise(List<Element?> elements) => elements.any(
    (element) =>
        element != null &&
        (_unseen.contains(element.baseElement) ||
            !(_values[element.baseElement] ?? const []).every(
              _findsKeysByEquality,
            )),
  );

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final initializer = node.initializer;
    if (initializer != null) {
      _given(node.declaredFragment?.element, initializer);
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitFormalParameterDefaultClause(FormalParameterDefaultClause node) {
    if (node.parent case FormalParameter(:final declaredFragment)) {
      _given(declaredFragment?.element, node.value);
    }
    super.visitFormalParameterDefaultClause(node);
  }

  @override
  void visitConstructorFieldInitializer(ConstructorFieldInitializer node) {
    _given(node.fieldName.element, node.expression);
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
    final written = switch (node.writeElement) {
      SetterElement(:final variable) => variable,
      final other => other,
    };
    if (written != null) {
      switch (node.operator.type) {
        case TokenType.EQ || TokenType.QUESTION_QUESTION_EQ:
          _given(written, node.rightHandSide);
        default:
          _unseen.add(written.baseElement);
      }
    }
    super.visitAssignmentExpression(node);
  }

  void _given(Element? element, Expression value) {
    if (element != null) (_values[element.baseElement] ??= []).add(value);
  }

  void _givenByCaller(FormalParameterElement? parameter) {
    final field = parameter == null ? null : fieldStoredBy(parameter);
    if (field != null) _unseen.add(field);
  }
}
