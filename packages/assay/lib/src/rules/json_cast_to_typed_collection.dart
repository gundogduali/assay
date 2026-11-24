import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports each cast of decoded JSON to a list, an iterable or a map of a
/// narrower element type than decoding gives:
/// `jsonDecode(text) as List<String>` and `json['tags'] as List<String>`
/// always throw where the value is a list, since decoding makes every list
/// a `List<dynamic>` and every map a `Map<String, dynamic>`, whatever their
/// elements are.
///
/// A value is decoded JSON where the rule can see that it is:
///
/// - the result of `jsonDecode`, of `decode` of a `JsonCodec` such as
///   `json`, of `convert` of a `JsonDecoder`, or of a function or a method
///   named in [decoders];
/// - an index into decoded JSON, `data['user']['tags']`, also through a
///   cast to `Map<String, dynamic>` or `List<dynamic>` or a `!`;
/// - a local variable that one of these initializes and nothing assigns
///   again;
/// - the parameter of a constructor, a method or a function named
///   `fromJson`, which by its name takes a decoded map.
///
/// A map or a list from anywhere else, which may well be built by hand with
/// typed elements, is left alone, and so is a cast to `List<dynamic>`,
/// `List<Object?>`, `Map<String, dynamic>` or `Map<String, Object?>`, which
/// holds. A violation covers the cast.
final class JsonCastToTypedCollection extends Rule {
  /// Creates the rule.
  const JsonCastToTypedCollection();

  /// The rule parameter that names further functions and methods whose
  /// result is decoded JSON.
  static const decoders = StringListRuleParameter(
    name: 'decoders',
    defaultValue: [],
    description:
        'The names of further functions and methods whose result is decoded '
        "JSON, such as a project's own wrapper of jsonDecode.",
  );

  @override
  String get name => 'json_cast_to_typed_collection';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Decoded JSON holds lists of dynamic and maps of String to dynamic, so '
      'this cast to a collection of a narrower type throws.';

  @override
  String get howToFix =>
      "Cast to 'List<dynamic>' or 'Map<String, dynamic>' and convert the "
      "elements, for example with 'List<String>.from' or a 'map' that casts "
      'each one.';

  @override
  RuleParameterSchema get parameterSchema =>
      const RuleParameterSchema([decoders]);

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final locals = _LocalCollector();
    unit.unit.accept(locals);
    final origins = _JsonOrigins(locals, parameters.valueOf(decoders).toSet());
    final casts = <AsExpression>[];
    unit.unit.accept(_JsonCastCollector(casts, origins));
    return [for (final cast in casts) violationAt(unit, cast)];
  }
}

/// Collects each cast of decoded JSON to a collection of a narrower type.
final class _JsonCastCollector extends RecursiveAstVisitor<void> {
  _JsonCastCollector(this._casts, this._origins);

  final List<AsExpression> _casts;
  final _JsonOrigins _origins;

  @override
  void visitAsExpression(AsExpression node) {
    if (_isNarrowCollection(node.type.type) &&
        _origins.isDecoded(node.expression)) {
      _casts.add(node);
    }
    super.visitAsExpression(node);
  }
}

/// Whether [type] is a list, an iterable or a map that decoded JSON is not.
bool _isNarrowCollection(DartType? type) {
  if (type is! InterfaceType) return false;
  final arguments = type.typeArguments;
  if (type.isDartCoreList || type.isDartCoreIterable) {
    return !_isTop(arguments.single);
  }
  if (type.isDartCoreMap) {
    final key = arguments.first;
    return !(key.isDartCoreString || _isTop(key)) || !_isTop(arguments.last);
  }
  return false;
}

/// Whether [type] is `dynamic` or `Object?`, which every element of decoded
/// JSON has.
bool _isTop(DartType type) =>
    type is DynamicType ||
    (type.isDartCoreObject &&
        type.nullabilitySuffix == NullabilitySuffix.question);

/// What tells whether a value is decoded JSON.
final class _JsonOrigins {
  _JsonOrigins(this._locals, this._decoders);

  final _LocalCollector _locals;

  /// The names of further functions and methods that decode JSON.
  final Set<String> _decoders;

  /// The local variables whose origin is being asked about, against a
  /// variable whose initializer leads back to itself.
  final Set<Element> _asked = {};

  /// Whether [expression] is decoded JSON, as far as the rule can see.
  bool isDecoded(Expression expression) => switch (expression) {
    ParenthesizedExpression(:final expression) ||
    AsExpression(:final expression) => isDecoded(expression),
    PostfixExpression(:final operand, :final operator)
        when operator.type == TokenType.BANG =>
      isDecoded(operand),
    IndexExpression() => _isDecodedTarget(expression.realTarget),
    MethodInvocation() => _decodes(expression),
    SimpleIdentifier(:final element) => _holdsDecoded(element),
    _ => false,
  };

  bool _isDecodedTarget(Expression target) =>
      _isCollectionOrDynamic(target.staticType) && isDecoded(target);

  /// Whether [invocation] calls one of the decoders of JSON.
  bool _decodes(MethodInvocation invocation) {
    final name = invocation.methodName.name;
    if (_decoders.contains(name)) return true;
    final element = invocation.methodName.element;
    if (element == null || !(element.library?.isInSdk ?? false)) return false;
    final owner = element.enclosingElement?.name;
    return switch (name) {
      'jsonDecode' => element is TopLevelFunctionElement,
      'decode' => owner == 'JsonCodec',
      'convert' => owner == 'JsonDecoder',
      _ => false,
    };
  }

  /// Whether the variable or the parameter [element] holds decoded JSON.
  bool _holdsDecoded(Element? element) {
    if (element is FormalParameterElement) {
      return element.enclosingElement?.name == 'fromJson' &&
          _isCollectionOrDynamic(element.type);
    }
    if (element is! LocalVariableElement ||
        _locals.assigned.contains(element) ||
        !_asked.add(element)) {
      return false;
    }
    final initializer = _locals.initializers[element];
    final decoded = initializer != null && isDecoded(initializer);
    _asked.remove(element);
    return decoded;
  }

  static bool _isCollectionOrDynamic(DartType? type) =>
      type is DynamicType ||
      (type is InterfaceType && (type.isDartCoreMap || type.isDartCoreList));
}

/// Collects the initializer of each local variable of a unit, and the local
/// variables that an assignment writes.
final class _LocalCollector extends RecursiveAstVisitor<void> {
  final Map<Element, Expression> initializers = {};
  final Set<Element> assigned = {};

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final element = node.declaredFragment?.element;
    final initializer = node.initializer;
    if (element is LocalVariableElement && initializer != null) {
      initializers[element] = initializer;
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    final written = node.writeElement;
    if (written is LocalVariableElement) assigned.add(written);
    super.visitAssignmentExpression(node);
  }
}
