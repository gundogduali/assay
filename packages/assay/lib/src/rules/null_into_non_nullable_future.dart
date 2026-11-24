import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/null_test_guards.dart';

/// Reports a value that may be `null` given to `Future<T>.value` or to
/// `complete` of a `Completer<T>` whose `T` cannot be `null`:
/// `Future<int>.value(cached)` with `cached` an `int?`.
///
/// Both take a nullable argument, so that `Future<void>.value()` needs
/// none, and the compiler lets any nullable value through; where `T` is not
/// nullable, a `null` then fails at run time with a type error, in the
/// future that awaits the value rather than where it was given. The type
/// `T` is the one written or inferred.
///
/// A `T` that may be nullable, such as `int?`, `void` or a type parameter,
/// is not reported, and neither is a value of the type `dynamic`, nor a
/// value that a null test before it guards, such as a field that the test
/// does not promote. A
/// missing value and a literal `null` are the analyzer's own warning. A
/// violation covers the value.
final class NullIntoNonNullableFuture extends Rule {
  /// Creates the rule.
  const NullIntoNonNullableFuture();

  @override
  String get name => 'null_into_non_nullable_future';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message =>
      'This value may be null, and the future it completes cannot hold '
      'null, so a null fails at run time where the future is awaited.';

  @override
  String get howToFix =>
      'Give a value that is not null, for example with a ! after a check or '
      "with '??', or make the future's type nullable.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final values = <Expression>[];
    unit.unit.accept(_NullableValues(values, unit.typeSystem));
    return [for (final value in values) violationAt(unit, value)];
  }
}

/// Collects each value that may be null given to a future that cannot hold
/// null.
final class _NullableValues extends RecursiveAstVisitor<void> {
  _NullableValues(this._values, this._types);

  final List<Expression> _values;
  final TypeSystem _types;

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final created = node.staticType;
    if (node.constructorName.name?.name == 'value' &&
        created is InterfaceType &&
        created.isDartAsyncFuture) {
      _check(node.argumentList, created.typeArguments.single);
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final completer = _completerOf(node);
    if (completer != null) {
      _check(node.argumentList, completer.typeArguments.single);
    }
    super.visitMethodInvocation(node);
  }

  /// Records the first argument of [arguments] where it may be null and
  /// [held], the type of the future, cannot be.
  void _check(ArgumentList arguments, DartType held) {
    final value = arguments.arguments.firstOrNull;
    final type = value is Expression ? value.staticType : null;
    if (value is! Expression ||
        value.unParenthesized is NullLiteral ||
        type == null ||
        type is DynamicType ||
        !_types.isNullable(type) ||
        isGuardedValue(value) ||
        _types.isPotentiallyNullable(held)) {
      return;
    }
    _values.add(value);
  }

  /// The completer of `dart:async`, with its type argument, whose
  /// `complete` [node] calls; `null` where it calls something else.
  static InterfaceType? _completerOf(MethodInvocation node) {
    final called = node.methodName.element?.baseElement;
    final receiver = node.realTarget?.staticType;
    if (node.methodName.name != 'complete' ||
        called is! MethodElement ||
        receiver is! InterfaceType) {
      return null;
    }
    final owner = called.enclosingElement;
    if (owner is! InterfaceElement ||
        owner.name != 'Completer' ||
        !owner.library.isDartAsync) {
      return null;
    }
    return receiver.asInstanceOf(owner);
  }
}
