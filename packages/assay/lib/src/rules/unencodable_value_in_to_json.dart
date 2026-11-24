import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each value of the map that a `toJson` method builds that
/// `jsonEncode` cannot encode, so that encoding the object throws.
///
/// `jsonEncode` writes numbers, strings, booleans, null, lists, and maps
/// whose keys are strings; any other object it asks for its `toJson`. The
/// rule reports a value whose static type is one that has none and is not
/// one of those:
///
/// - a `DateTime`, a `Duration`, a `Uri`, a `BigInt`, a `RegExp` or a `Set`;
/// - an enum value whose enum declares no `toJson`, since a `toJson` of an
///   extension is not one that the encoder can call;
/// - a lazy iterable that a method of the SDK gives, such as the result of
///   `map` or `where` without `toList`;
/// - a map whose keys cannot be strings;
/// - a list or a map whose elements are one of these.
///
/// It looks only at a map literal that the method returns, and at the map
/// literals and list literals in it. It is silent in a library that imports
/// a store that takes such values itself, as `cloud_firestore` takes a
/// `DateTime`, and in a class that an annotation of a package that
/// generates the code of JSON marks. A violation covers the value.
final class UnencodableValueInToJson extends Rule {
  /// Creates the rule.
  const UnencodableValueInToJson();

  @override
  String get name => 'unencodable_value_in_to_json';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'jsonEncode cannot encode this value: it is not a number, a string, a '
      'bool, null, a list or a map of string keys, and has no toJson, so '
      'encoding throws.';

  @override
  String get howToFix =>
      'Convert the value to one JSON holds, as a DateTime with '
      "'toIso8601String()', a set or a lazy iterable with 'toList()' and an "
      "enum value with 'name'.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (_importsStoreOfItsOwn(unit.unit)) return const [];
    final values = <Expression>[];
    unit.unit.accept(_ToJsonCollector(values, unit));
    return [for (final value in values) violationAt(unit, value)];
  }
}

/// The packages of stores that take values that JSON cannot hold, such as a
/// `DateTime`, in what a `toJson` gives them.
const _storesOfTheirOwn = {
  'cloud_firestore',
  'hive',
  'hive_ce',
  'isar',
  'sembast',
};

/// The packages whose annotations mark a class whose JSON code is
/// generated.
const _generatorAnnotations = {
  'json_annotation',
  'freezed_annotation',
  'dart_mappable',
  'built_value',
};

bool _importsStoreOfItsOwn(CompilationUnit unit) => unit.directives.any(
  (directive) =>
      directive is ImportDirective &&
      _storesOfTheirOwn.contains(_packageOf(directive.uri.stringValue)),
);

/// The name of the package of the address [uri], or `null` where it is not
/// one of a package.
String? _packageOf(String? uri) {
  final parsed = uri == null ? null : Uri.tryParse(uri);
  return parsed != null && parsed.isScheme('package')
      ? parsed.pathSegments.firstOrNull
      : null;
}

/// Collects the values that `jsonEncode` cannot encode in the maps that the
/// `toJson` methods of a unit return.
final class _ToJsonCollector extends RecursiveAstVisitor<void> {
  _ToJsonCollector(this._values, this._unit);

  final List<Expression> _values;
  final ResolvedUnit _unit;

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme == 'toJson' &&
        !node.isStatic &&
        !_isGenerated(node.parent?.parent)) {
      _returnedOf(node.body).forEach(_judge);
    }
    super.visitMethodDeclaration(node);
  }

  /// Whether [declaration] carries an annotation of a package that
  /// generates the code of JSON.
  static bool _isGenerated(AstNode? declaration) =>
      declaration is Declaration &&
      declaration.metadata.any(
        (annotation) => _generatorAnnotations.contains(
          _packageOf(annotation.element?.library?.uri.toString()),
        ),
      );

  /// The expressions that [body] returns itself, not those of a function
  /// inside it.
  static List<Expression> _returnedOf(FunctionBody body) {
    if (body is ExpressionFunctionBody) return [body.expression];
    final returns = _ReturnCollector();
    body.accept(returns);
    return returns.returned;
  }

  /// Reports what [value] holds that cannot be encoded, looking into the
  /// map and list literals it is made of.
  void _judge(Expression value) {
    switch (value.unParenthesized) {
      case SetOrMapLiteral(:final elements):
        for (final entry in _entriesOf(elements)) {
          _judge(entry.value);
        }
      case ListLiteral(:final elements):
        elements.whereType<Expression>().forEach(_judge);
      case final expression when _cannotBeEncoded(expression):
        _values.add(expression);
    }
  }

  /// The entries of a map literal of [elements], those under an `if` or a
  /// `for` among them.
  static Iterable<MapLiteralEntry> _entriesOf(
    Iterable<CollectionElement> elements,
  ) sync* {
    for (final element in elements) {
      switch (element) {
        case MapLiteralEntry():
          yield element;
        case IfElement(:final thenElement, :final elseElement):
          yield* _entriesOf([thenElement, ?elseElement]);
        case ForElement(:final body):
          yield* _entriesOf([body]);
        default:
          break;
      }
    }
  }

  bool _cannotBeEncoded(Expression expression) =>
      _isLazyIterable(expression) ||
      _isUnencodable(expression.staticType, depth: 0);

  /// Whether [expression] is a lazy iterable that a method of the SDK gives,
  /// as `map` and `where` do.
  static bool _isLazyIterable(Expression expression) {
    final type = expression.staticType;
    return expression is MethodInvocation &&
        type is InterfaceType &&
        type.isDartCoreIterable &&
        (expression.methodName.element?.library?.isInSdk ?? false);
  }

  /// Whether a value of [type] can be neither written by `jsonEncode` nor
  /// asked for its `toJson`.
  bool _isUnencodable(DartType? type, {required int depth}) {
    if (type is! InterfaceType || depth > _deepestNesting) return false;
    if (type.isDartCoreList) {
      return _isUnencodable(type.typeArguments.single, depth: depth + 1);
    }
    if (type.isDartCoreMap) {
      final [key, value] = type.typeArguments;
      return _keyIsNeverString(key) || _isUnencodable(value, depth: depth + 1);
    }
    return type.isDartCoreSet ||
        _isCoreValueWithoutToJson(type) ||
        _isEnumWithoutToJson(type);
  }

  /// Whether the keys of a map of the key type [key] can be no string: a
  /// type of a class that `String` is not a subtype of. A type variable
  /// can be `String`, and is left alone.
  bool _keyIsNeverString(DartType key) =>
      key is InterfaceType &&
      !_unit.typeSystem.isSubtypeOf(_unit.typeProvider.stringType, key);

  static bool _isCoreValueWithoutToJson(InterfaceType type) =>
      type.element.library.isDartCore &&
      const {
        'DateTime',
        'Duration',
        'Uri',
        'BigInt',
        'RegExp',
      }.contains(type.element.name);

  bool _isEnumWithoutToJson(InterfaceType type) =>
      type.element is EnumElement &&
      type.lookUpMethod('toJson', _unit.libraryElement) == null;
}

/// The deepest that the rule looks into the element types of lists and
/// maps.
const _deepestNesting = 3;

/// Collects the expressions that the return statements of a body return,
/// leaving out those of the functions inside it.
final class _ReturnCollector extends RecursiveAstVisitor<void> {
  final List<Expression> returned = [];

  @override
  void visitReturnStatement(ReturnStatement node) {
    if (node.expression case final expression?) returned.add(expression);
  }

  @override
  void visitFunctionExpression(FunctionExpression node) {}
}
