/// Which values of a unit are decoded JSON, as far as a rule can see, for
/// the rules that report what decoded JSON cannot be cast to.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';

/// The rule parameter that names further functions and methods whose
/// result is decoded JSON.
const jsonDecoders = StringListRuleParameter(
  name: 'decoders',
  defaultValue: [],
  description:
      'The names of further functions and methods whose result is decoded '
      "JSON, such as a project's own wrapper of jsonDecode.",
);

/// What tells whether a value of one unit is decoded JSON.
///
/// A value is decoded JSON where it is:
///
/// - the result of `jsonDecode`, of `decode` of a `JsonCodec` such as
///   `json`, of `convert` of a `JsonDecoder`, or of a function or a method
///   named in the rule parameter [jsonDecoders];
/// - an index into decoded JSON, `data['user']['tags']`, also through a
///   cast to `Map<String, dynamic>` or `List<dynamic>` or a `!`;
/// - a local variable that one of these initializes and nothing assigns
///   again;
/// - the parameter of a constructor, a method or a function named
///   `fromJson`, which by its name takes a decoded map.
final class DecodedJson {
  /// Creates what tells the decoded JSON of [unit], where [decoders] names
  /// the further functions and methods whose result is decoded JSON.
  factory DecodedJson.of(CompilationUnit unit, Iterable<String> decoders) {
    final locals = _LocalCollector();
    unit.accept(locals);
    return DecodedJson._(locals, decoders.toSet());
  }

  DecodedJson._(this._locals, this._decoders);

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
