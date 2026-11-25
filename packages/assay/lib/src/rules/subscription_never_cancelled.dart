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
import 'package:assay/src/rules/stream_ends.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/widget_arguments.dart';

/// Reports a subscription to a stream that is thrown away where it is
/// made, in a class whose objects end: `repository.changes.listen(_onChange);`
/// as a statement of a class with a `dispose` or a `close`, such as a
/// `ChangeNotifier`, a `State` or a `Cubit`.
///
/// Nothing can cancel a subscription that nothing holds. When the object
/// is disposed or closed, the stream still calls it: a `ChangeNotifier`
/// then notifies after `dispose`, a `State` calls `setState` after it has
/// left the tree, and a `Cubit` emits after `close`, which throws.
///
/// Reported only in a class that declares or inherits an instance method
/// named `dispose` or `close`, outside the test side of a project, for a
/// `listen` of `dart:async` whose subscription is the value of a statement
/// of its own. Not reported where the stream may end by itself or with
/// the object, see [isKeptOrEnded] and [endsByItself]: a stream made from
/// values or a future (`Stream.value`, `Stream.fromIterable`,
/// `Stream.fromFuture`, `future.asStream()`) or cut short with `take`; a
/// stream read from a field that the class releases, or names in its own
/// `dispose`, `close` or `stop`, such as the stream of its own controller,
/// of a cubit it closes or of a process it kills; a stream of a local
/// variable or a parameter that the function also keeps or hands on; and
/// a stream of an object of `dart:io`, such as the output of a process or
/// a socket, which ends with it. A `listen` given an `onDone` expects its
/// stream to end, as a pipe from one stream into a sink does, and is not
/// reported either.
///
/// A violation covers the `listen` call.
final class SubscriptionNeverCancelled extends Rule {
  /// Creates the rule.
  const SubscriptionNeverCancelled();

  @override
  String get name => 'subscription_never_cancelled';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'Nothing holds this subscription, so nothing cancels it: it keeps '
      'calling back after the object is disposed or closed.';

  @override
  String get howToFix =>
      "Keep the subscription in a field and cancel it in 'dispose' or "
      "'close'.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide(unit.unit.declaredFragment).holds(unit.libraryElement)) {
      return const [];
    }
    final calls = <MethodInvocation>[];
    unit.unit.accept(_DroppedSubscriptions(calls));
    return [for (final call in calls) violationAt(unit, call)];
  }
}

/// Collects each `listen` whose subscription is dropped in a class whose
/// objects end.
final class _DroppedSubscriptions extends RecursiveAstVisitor<void> {
  _DroppedSubscriptions(this._calls);

  final List<MethodInvocation> _calls;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final element = node.declaredFragment?.element;
    if (element != null && _ends(element)) {
      final finder = _DroppedListens(endedFieldsOf(node));
      node.body.accept(finder);
      _calls.addAll(finder.calls);
    }
    super.visitClassDeclaration(node);
  }
}

/// Whether objects of [element] end: it declares or inherits an instance
/// method named `dispose` or `close`.
bool _ends(InterfaceElement element) => [
  element,
  for (final supertype in element.allSupertypes) supertype.element,
].any((type) => _endingNames.any((name) => _hasInstanceMethod(type, name)));

const _endingNames = ['dispose', 'close'];

bool _hasInstanceMethod(InterfaceElement type, String name) {
  final method = type.getMethod(name);
  return method != null && !method.isStatic;
}

/// Finds each `listen` of `dart:async` whose subscription is a statement of
/// its own, on a stream that does not end by itself or with the object.
final class _DroppedListens extends RecursiveAstVisitor<void> {
  _DroppedListens(this._released);

  final Set<FieldElement> _released;

  final List<MethodInvocation> calls = [];

  @override
  void visitExpressionStatement(ExpressionStatement node) {
    final expression = node.expression.unParenthesized;
    if (expression is MethodInvocation && _isDroppedListen(expression)) {
      calls.add(expression);
    }
    super.visitExpressionStatement(node);
  }

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    // A class declared in a class is judged on its own.
  }

  bool _isDroppedListen(MethodInvocation call) {
    final stream = call.realTarget;
    final method = call.methodName.element;
    return call.methodName.name == 'listen' &&
        stream != null &&
        method is MethodElement &&
        method.library.isDartAsync &&
        _isSubscription(call.staticType) &&
        namedArgumentOf(call.argumentList, 'onDone') == null &&
        !endsByItself(stream) &&
        !isKeptOrEnded(stream, ended: _released);
  }
}

bool _isSubscription(DartType? type) =>
    type is InterfaceType &&
    type.element.name == 'StreamSubscription' &&
    type.element.library.isDartAsync;
