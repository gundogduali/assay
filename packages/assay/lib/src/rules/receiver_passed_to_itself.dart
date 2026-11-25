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
import 'package:assay/src/rules/same_code.dart';

/// Reports a collection, or a string, passed to a method of its own that
/// cannot mean it: `items.addAll(items)`, `seen.removeAll(seen)`,
/// `name.contains(name)`.
///
/// What the call does then is fixed by the SDK, and none of it is what a
/// call is written for (each checked on the VM):
///
/// - `addAll` of a `List` or a `Queue`, and `removeAll` of a `Set`, change
///   the collection while they read it: they throw a
///   `ConcurrentModificationError`, or never end.
/// - `addAll` of a `Set` or a `Map`, and `retainAll` of a `Set`, change
///   nothing.
/// - `containsAll` of a `Set` is always true, `difference` always empty,
///   and `contains`, `startsWith` and `endsWith` of a `String` always
///   true. (`contains` of a collection given itself is left to the SDK
///   lint `collection_methods_unrelated_type`.)
///
/// Only the methods of the SDK are judged, not an override of them in the
/// project. The receiver and the argument must be the same code that reads
/// the same object: a local variable, a parameter, `this`, or a field,
/// also of a chain of them. A getter written in the source or a call may
/// give another object the second time and is not judged. Methods whose
/// answer for the same value is defined and meant, such as `compareTo`,
/// `setRange` or `followedBy`, are not reported.
///
/// A violation covers the call and says what it does.
final class ReceiverPassedToItself extends Rule {
  /// Creates the rule.
  const ReceiverPassedToItself();

  @override
  String get name => 'receiver_passed_to_itself';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This passes a value to a method of its own that cannot mean it: the '
      'call throws, changes nothing or always gives the same answer.';

  @override
  String get howToFix => 'Pass the value that was meant, or drop the call.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final calls = <(MethodInvocation, _Outcome)>[];
    unit.unit.accept(_SelfCalls(calls));
    return [
      for (final (call, outcome) in calls)
        _saying(violationAt(unit, call), call.methodName.name, outcome),
    ];
  }

  /// [general] with the message of [outcome] for the method [method].
  Violation _saying(Violation general, String method, _Outcome outcome) =>
      Violation(
        rule: general.rule,
        file: general.file,
        range: general.range,
        message: switch (outcome) {
          _Outcome.throws =>
            "This passes the collection to its own '$method', which changes "
                'it while it reads it: that throws a '
                'ConcurrentModificationError or never ends.',
          _Outcome.changesNothing =>
            "This passes the collection to its own '$method', which then "
                'changes nothing.',
          _Outcome.sameAnswer =>
            "This passes the value to its own '$method', whose answer is "
                'then always the same.',
        },
        howToFix: howToFix,
      );
}

/// What a method does when it is given the object it is called on.
enum _Outcome { throws, changesNothing, sameAnswer }

/// What each judged method does when given its own receiver, by the class
/// of the SDK that the receiver is and the name of the method.
const _outcomes = <String, Map<String, _Outcome>>{
  'List': {'addAll': _Outcome.throws},
  'Queue': {'addAll': _Outcome.throws},
  'Set': {
    'removeAll': _Outcome.throws,
    'addAll': _Outcome.changesNothing,
    'retainAll': _Outcome.changesNothing,
    'containsAll': _Outcome.sameAnswer,
    'difference': _Outcome.sameAnswer,
  },
  'Map': {'addAll': _Outcome.changesNothing},
  'String': {
    'contains': _Outcome.sameAnswer,
    'startsWith': _Outcome.sameAnswer,
    'endsWith': _Outcome.sameAnswer,
  },
};

/// Collects each call of a judged method of the SDK given its own receiver.
final class _SelfCalls extends RecursiveAstVisitor<void> {
  _SelfCalls(this._calls);

  final List<(MethodInvocation, _Outcome)> _calls;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final outcome = _outcomeOf(node);
    if (outcome != null) _calls.add((node, outcome));
    super.visitMethodInvocation(node);
  }
}

/// What [call] does, where it gives a judged method of the SDK its own
/// receiver; `null` for any other call.
_Outcome? _outcomeOf(MethodInvocation call) {
  final receiver = call.realTarget;
  final arguments = call.argumentList.arguments;
  final method = call.methodName.element;
  if (receiver == null ||
      arguments.length != 1 ||
      method is! MethodElement ||
      !_isOfSdk(method)) {
    return null;
  }
  final argument = arguments.single;
  if (!sameCode(receiver, argument) || !_readsOneObject(receiver)) {
    return null;
  }
  for (final kind in _kindsOf(receiver.staticType)) {
    final outcome = _outcomes[kind]?[call.methodName.name];
    if (outcome != null) return outcome;
  }
  return null;
}

bool _isOfSdk(Element method) {
  final library = method.library;
  return library != null &&
      (library.isDartCore || library.uri.toString() == 'dart:collection');
}

/// The names of the classes of the SDK, among those judged, that [type]
/// is or implements, the nearest first.
Iterable<String> _kindsOf(DartType? type) sync* {
  if (type is! InterfaceType) return;
  for (final candidate in [type, ...type.element.allSupertypes]) {
    final name = candidate.element.name;
    if (name != null &&
        _outcomes.containsKey(name) &&
        _isOfSdk(candidate.element)) {
      yield name;
    }
  }
}

/// Whether [expression] reads one object both times it is evaluated in a
/// call: a local variable, a parameter, `this`, or a field, alone or at
/// the end of a chain of them.
bool _readsOneObject(Expression expression) =>
    switch (expression.unParenthesized) {
      ThisExpression() => true,
      SimpleIdentifier(:final element) => _isVariable(element),
      PrefixedIdentifier(:final prefix, :final identifier) =>
        _readsOneObject(prefix) && _isVariable(identifier.element),
      PropertyAccess(:final target?, :final propertyName, :final isCascaded) =>
        !isCascaded &&
            _readsOneObject(target) &&
            _isVariable(propertyName.element),
      _ => false,
    };

bool _isVariable(Element? element) => switch (element) {
  LocalVariableElement() || FormalParameterElement() => true,
  PropertyAccessorElement(:final isOriginVariable) => isOriginVariable,
  _ => false,
};
