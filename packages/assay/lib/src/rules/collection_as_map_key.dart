import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// The maps and sets of the SDK that find a key by its `==`, by their
/// library.
const _hashedCollections = {
  'dart:core': {'Map', 'Set'},
  'dart:collection': {'HashMap', 'LinkedHashMap', 'HashSet', 'LinkedHashSet'},
};

/// Reports a map whose keys, or a set whose elements, are collections:
/// `Map<List<int>, String>`, `Set<Set<String>>`, `{[1, 2]: 'a'}`.
///
/// A list, a set, a map or an iterable of the SDK is equal only to itself,
/// so a key built anew with the same contents never finds its entry:
/// `labels[[1, 2]]` is null whatever `labels` holds, and a set takes the
/// same contents twice.
///
/// It is reported where the type is written: as the key type argument of a
/// `Map`, a `HashMap` or a `LinkedHashMap`, or the element type argument of
/// a `Set`, a `HashSet` or a `LinkedHashSet`, in a type annotation, in the
/// type arguments of a collection literal or of a call of a constructor of
/// them. A collection literal without type arguments whose inferred key or
/// element type is a collection is reported at the literal, unless it holds
/// nothing, or initializes a variable or is returned from a function whose
/// written type already says so, where that type is reported. The uses of
/// a declaration are not reported again.
///
/// A collection is a value of a class of the SDK that is an `Iterable` or a
/// `Map`; a type of a package that may well define an `==` that compares
/// the contents is left alone, and so are a type parameter, `Object`,
/// `dynamic` and a record, which compares its fields. A map or a set that
/// compares by identity on purpose or by a function of its own is left
/// alone: one made by an `identity` constructor or given `equals:`, a
/// `SplayTreeMap` or a `SplayTreeSet`, and the type written for a variable
/// that such a creation initializes.
///
/// A violation covers the written key or element type, or the literal.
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
    final found = <AstNode>[];
    unit.unit.accept(_CollectionKeys(found));
    return [for (final node in found) violationAt(unit, node)];
  }
}

/// Collects each written key or element type that is a collection, and
/// each literal without type arguments that infers one.
final class _CollectionKeys extends RecursiveAstVisitor<void> {
  _CollectionKeys(this._found);

  final List<AstNode> _found;

  @override
  void visitNamedType(NamedType node) {
    final key = node.typeArguments?.arguments.firstOrNull;
    if (key != null &&
        _isHashed(node.element) &&
        _isCollection(key.type) &&
        !_comparesOtherwise(node)) {
      _found.add(key);
    }
    super.visitNamedType(node);
  }

  @override
  void visitSetOrMapLiteral(SetOrMapLiteral node) {
    final written = node.typeArguments?.arguments.firstOrNull;
    if (written != null) {
      if (_isCollection(written.type)) _found.add(written);
    } else if (node.elements.isNotEmpty &&
        _isCollection(_keyTypeOf(node.staticType)) &&
        !_isTypedByItsPlace(node)) {
      _found.add(node);
    }
    super.visitSetOrMapLiteral(node);
  }
}

/// Whether [element] is a class of the SDK that finds a key by its `==`.
bool _isHashed(Element? element) {
  if (element is! ClassElement) return false;
  final library = element.library.uri.toString();
  return _hashedCollections[library]?.contains(element.name) ?? false;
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

/// The key type of [type], a map, or its element type, a set; `null` for
/// any other type.
DartType? _keyTypeOf(DartType? type) =>
    type is InterfaceType && (type.isDartCoreMap || type.isDartCoreSet)
    ? type.typeArguments.first
    : null;

/// Whether the map or the set of the written type [node] compares its keys
/// otherwise than by their `==`: [node] names the class of a creation that
/// says so, or is the type of variables that such creations initialize.
bool _comparesOtherwise(NamedType node) => switch (node.parent) {
  ConstructorName(parent: final InstanceCreationExpression creation) =>
    _comparesByOwnMeans(creation),
  VariableDeclarationList(:final variables) => variables.every(
    (variable) => switch (variable.initializer?.unParenthesized) {
      final InstanceCreationExpression creation => _comparesByOwnMeans(
        creation,
      ),
      _ => false,
    },
  ),
  _ => false,
};

/// Whether [creation] makes a map or a set that compares its keys
/// otherwise than by their `==`: by identity, by a function it is given,
/// or by an order.
bool _comparesByOwnMeans(InstanceCreationExpression creation) {
  final constructor = creation.constructorName;
  final made = creation.staticType?.element?.name;
  return constructor.name?.name == 'identity' ||
      made == 'SplayTreeMap' ||
      made == 'SplayTreeSet' ||
      creation.argumentList.arguments.any(
        (argument) =>
            argument is NamedArgument && argument.name.lexeme == 'equals',
      );
}

/// Whether the type of [literal] is written where it stands: it initializes
/// a variable of a written type, or a function of a written return type
/// returns it.
bool _isTypedByItsPlace(SetOrMapLiteral literal) {
  var parent = literal.parent;
  while (parent is ParenthesizedExpression) {
    parent = parent.parent;
  }
  return switch (parent) {
    VariableDeclaration(parent: VariableDeclarationList(:final type)) =>
      type != null,
    final ReturnStatement statement => _hasWrittenReturnType(statement),
    final ExpressionFunctionBody body => _hasWrittenReturnType(body),
    _ => false,
  };
}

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
