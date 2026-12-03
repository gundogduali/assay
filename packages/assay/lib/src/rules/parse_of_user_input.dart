import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/caught_errors.dart';
import 'package:assay/src/rules/flutter_types.dart';
import 'package:assay/src/rules/known_conditions.dart';
import 'package:assay/src/rules/same_code.dart';
import 'package:assay/src/rules/widget_expressions.dart';

/// The classes of `dart:core` whose `parse` reads a number or a date.
const _parsing = {'int', 'double', 'num', 'DateTime'};

/// The text fields of Flutter whose callbacks are given what is typed.
const _textFields = ['TextField', 'TextFormField', 'CupertinoTextField'];

/// The arguments of a text field that are given the text as it is typed or
/// submitted, before anything has checked it.
const _typedTextCallbacks = {
  'onChanged',
  'onSubmitted',
  'onFieldSubmitted',
  'validator',
};

/// The members of `String` that leave typed text as unchecked as it was.
const _trims = {'trim', 'trimLeft', 'trimRight'};

/// The classes of `dart:core` whose `catch` catches a `FormatException`.
const _catchingFormatErrors = {'FormatException', 'Exception'};

/// Reports `int.parse`, `double.parse`, `num.parse` and `DateTime.parse` of
/// text a person typed: `int.parse(amount.text)`. Such text is often no
/// number, `12,5` or `12a`, and `parse` then throws a `FormatException`.
///
/// Text is typed where the rule can see that it is:
///
/// - the `text` of a `TextEditingController` of Flutter;
/// - the parameter of a function literal given as `onChanged`,
///   `onSubmitted`, `onFieldSubmitted` or `validator` to a `TextField`, a
///   `TextFormField` or a `CupertinoTextField` of Flutter, which nothing
///   assigns;
/// - a local variable that one of these initializes and nothing assigns
///   again;
///
/// also through brackets, a `!`, the left side of a `??`, or a `trim`,
/// `trimLeft` or `trimRight`. `onSaved` is not asked: it runs once the
/// validators of the form have passed.
///
/// A `parse` in the body of a `try` of the same function that catches a
/// `FormatException`, an `Exception` or everything is left alone, and so
/// is `tryParse`, and a `parse` of text that the function has checked
/// with `tryParse` of the same class before, leaving where it gave null:
/// `if (int.tryParse(text) == null) return 'Not a number';`.
///
/// A violation covers the call.
final class ParseOfUserInput extends Rule {
  /// Creates the rule.
  const ParseOfUserInput();

  @override
  String get name => 'parse_of_user_input';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      "This parses text a person typed with 'parse', which throws a "
      'FormatException where the text is not a number or a date, such as '
      "'12,5' or '12a'.";

  @override
  String get howToFix =>
      "Use 'tryParse' and show an error where it gives null.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final typed = _TypedText.of(unit.unit);
    final calls = <MethodInvocation>[];
    unit.unit.accept(_UncheckedParses(calls, typed));
    return [for (final call in calls) violationAt(unit, call)];
  }
}

/// Collects each `parse` of typed text that no `try` around it catches.
final class _UncheckedParses extends RecursiveAstVisitor<void> {
  _UncheckedParses(this._calls, this._typed);

  final List<MethodInvocation> _calls;
  final _TypedText _typed;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final text = _isParse(node) ? _textOf(node) : null;
    if (text != null &&
        _typed.isTyped(text) &&
        !isCaughtAround(node, _catchingFormatErrors) &&
        !_isCheckedBefore(node, text)) {
      _calls.add(node);
    }
    super.visitMethodInvocation(node);
  }

  /// Whether `tryParse` of the class of [call], of the same code as [text],
  /// is known not to have given null where [call] runs, as after
  /// `if (int.tryParse(text) == null) return 'Not a number';`.
  static bool _isCheckedBefore(MethodInvocation call, Expression text) {
    final owner = call.methodName.element?.enclosingElement;
    return isKnownAt(call, (condition, {required isTrue}) {
      final tried = _testedForNull(condition, isNull: !isTrue);
      return tried is MethodInvocation &&
          tried.methodName.name == 'tryParse' &&
          tried.methodName.element?.enclosingElement == owner &&
          switch (tried.argumentList.arguments) {
            [final Expression tested, ...] => sameCode(
              tested.unParenthesized,
              text.unParenthesized,
            ),
            _ => false,
          };
    });
  }

  /// The value that [condition] compares with `null`, where the condition
  /// holds when that value is null and [isNull] is `true`, `value == null`,
  /// or when it is not null and [isNull] is `false`, `value != null`;
  /// `null` for any other condition.
  static Expression? _testedForNull(
    Expression condition, {
    required bool isNull,
  }) {
    if (condition is! BinaryExpression) return null;
    final wanted = isNull ? TokenType.EQ_EQ : TokenType.BANG_EQ;
    if (condition.operator.type != wanted) return null;
    return switch ((condition.leftOperand, condition.rightOperand)) {
      (NullLiteral(), final value) || (final value, NullLiteral()) => value,
      _ => null,
    };
  }

  /// Whether [call] is the static `parse` of a number or a date of
  /// `dart:core`.
  static bool _isParse(MethodInvocation call) {
    final method = call.methodName.element;
    if (call.methodName.name != 'parse' ||
        method is! MethodElement ||
        !method.isStatic) {
      return false;
    }
    final owner = method.enclosingElement;
    return owner != null &&
        (owner.library?.isDartCore ?? false) &&
        _parsing.contains(owner.name);
  }

  /// The text that [call] parses: its first positional argument.
  static Expression? _textOf(MethodInvocation call) =>
      switch (call.argumentList.arguments) {
        [final Expression text, ...] => text,
        _ => null,
      };
}

/// What tells whether a value of one unit is text a person typed.
final class _TypedText extends RecursiveAstVisitor<void> {
  /// What tells the typed text of [unit].
  factory _TypedText.of(CompilationUnit unit) {
    final typed = _TypedText._();
    unit.accept(typed);
    return typed;
  }

  _TypedText._();

  /// The parameters of the callbacks of the text fields.
  final Set<Element> _callbackParameters = {};

  /// The initializer of each local variable that has one.
  final Map<Element, Expression> _initializers = {};

  /// The local variables and parameters that an assignment writes.
  final Set<Element> _assigned = {};

  /// The local variables whose value is being asked about, against a
  /// variable whose initializer leads back to itself.
  final Set<Element> _asked = {};

  /// Whether [value] is text a person typed, as far as the rule can see.
  bool isTyped(Expression value) {
    final inner = _seenThrough(value);
    if (inner != null) return isTyped(inner);
    return switch (value) {
      PrefixedIdentifier(:final identifier) => _isControllerText(
        identifier.element,
      ),
      PropertyAccess(:final propertyName) => _isControllerText(
        propertyName.element,
      ),
      SimpleIdentifier(:final element) =>
        _isControllerText(element) || _holdsTyped(element),
      _ => false,
    };
  }

  /// The value that [value] passes on as it is: what stands in its
  /// brackets, before its `!` or on the left of its `??`, or what its
  /// `trim` is called on. `null` for any other value.
  static Expression? _seenThrough(Expression value) => switch (value) {
    ParenthesizedExpression(:final expression) => expression,
    PostfixExpression(:final operand, :final operator)
        when operator.type == TokenType.BANG =>
      operand,
    BinaryExpression(:final leftOperand, :final operator)
        when operator.type == TokenType.QUESTION_QUESTION =>
      leftOperand,
    MethodInvocation(:final target?, :final methodName)
        when _trims.contains(methodName.name) &&
            (methodName.element?.library?.isDartCore ?? false) =>
      target,
    _ => null,
  };

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final widget = widgetClassCreatedBy(node);
    if (widget != null &&
        _textFields.any((name) => isFlutterClass(widget, name))) {
      for (final argument in node.argumentList.arguments) {
        if (argument is NamedArgument &&
            _typedTextCallbacks.contains(argument.name.lexeme)) {
          _addParameterOf(argument.argumentExpression.unParenthesized);
        }
      }
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final element = node.declaredFragment?.element;
    final initializer = node.initializer;
    if (element is LocalVariableElement && initializer != null) {
      _initializers[element] = initializer;
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression node) {
    switch (node.writeElement) {
      case final LocalVariableElement local:
        _assigned.add(local);
      case final FormalParameterElement parameter:
        _assigned.add(parameter);
    }
    super.visitAssignmentExpression(node);
  }

  /// Adds the first parameter of [callback], where it is a function literal
  /// that takes one positionally.
  void _addParameterOf(Expression callback) {
    if (callback is! FunctionExpression) return;
    final first = callback.parameters?.parameters.firstOrNull;
    final element = first?.declaredFragment?.element;
    if (element != null && element.isPositional) {
      _callbackParameters.add(element);
    }
  }

  /// Whether the variable or the parameter [element] holds typed text.
  bool _holdsTyped(Element? element) {
    if (element == null || _assigned.contains(element)) return false;
    if (_callbackParameters.contains(element)) return true;
    if (element is! LocalVariableElement || !_asked.add(element)) {
      return false;
    }
    final initializer = _initializers[element];
    final typed = initializer != null && isTyped(initializer);
    _asked.remove(element);
    return typed;
  }

  /// Whether [element] is the `text` of a `TextEditingController` of
  /// Flutter.
  static bool _isControllerText(Element? element) =>
      isFlutterMember(element, of: 'TextEditingController', named: 'text');
}
