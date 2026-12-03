import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/caught_errors.dart';
import 'package:assay/src/rules/known_conditions.dart';
import 'package:assay/src/rules/same_code.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// The lookups of an iterable that throw where no element matches, unless
/// they are given an `orElse`.
const _lookups = {'firstWhere', 'lastWhere', 'singleWhere'};

/// The classes of `dart:core` whose `catch` catches a `StateError`.
const _catchingStateErrors = {'StateError', 'Error'};

/// Reports `firstWhere`, `lastWhere` and `singleWhere` of an iterable called
/// without an `orElse`: `items.firstWhere((item) => item.id == id)`. Each
/// throws a `StateError` when no element matches.
///
/// The lookups are the members of the iterables, lists, sets and queues of
/// `dart:core` and `dart:collection`. An `orElse` given as the literal
/// `null` is no `orElse`.
///
/// A lookup in the body of a `try` of the same function that catches a
/// `StateError`, an `Error` or everything is left alone, and so is a lookup
/// where `any` of the same receiver with the same test is known true: in
/// the then-part of `if (items.any(test))`, on the right of `&&`, or after
/// `if (!items.any(test)) return;`. Nothing on the test side of a project
/// is judged, where a lookup that finds nothing fails the test that makes
/// it.
///
/// A violation covers the name of the member, and its message names it.
/// The message of `singleWhere` says that it also throws where more than
/// one element matches, which an `orElse` does not change.
final class FirstWhereWithoutOrElse extends Rule {
  /// Creates the rule.
  const FirstWhereWithoutOrElse();

  @override
  String get name => 'first_where_without_or_else';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      "This lookup has no 'orElse', so it throws a StateError when no "
      'element matches.';

  @override
  String get howToFix =>
      "Use 'firstWhereOrNull' of package:collection and handle null, or "
      "give the lookup an 'orElse'.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final names = <SimpleIdentifier>[];
    unit.unit.accept(_LookupsWithoutFallback(names));
    return [
      for (final name in names)
        saying(
          violationAt(unit, name),
          message: _messageFor(name.name),
          howToFix: _howToFixFor(name.name),
        ),
    ];
  }

  static String _messageFor(String member) => member == 'singleWhere'
      ? "'singleWhere' throws a StateError when no element matches and when "
            "more than one does, and this call gives it no 'orElse', which "
            'covers only the first.'
      : "'$member' throws a StateError when no element matches, and this "
            "call gives it no 'orElse'.";

  static String _howToFixFor(String member) => member == 'singleWhere'
      ? "Use 'singleWhereOrNull' of package:collection and handle null, which "
            'it gives where no element or more than one matches.'
      : "Use '${member}OrNull' of package:collection and handle null, or give "
            "'$member' an 'orElse'.";
}

/// Collects the name of each lookup of an iterable without an `orElse`
/// that no `try` around it catches.
final class _LookupsWithoutFallback extends RecursiveAstVisitor<void> {
  _LookupsWithoutFallback(this._names);

  final List<SimpleIdentifier> _names;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final member = node.methodName;
    if (_lookups.contains(member.name) &&
        _isCollectionMember(member.element) &&
        !_hasFallback(node.argumentList) &&
        !isCaughtAround(node, _catchingStateErrors) &&
        !_isFoundForCertain(node)) {
      _names.add(member);
    }
    super.visitMethodInvocation(node);
  }
}

/// Whether [lookup] is known to find an element: `any` of the same
/// receiver with the same test, both the same code, is known true where it
/// runs.
bool _isFoundForCertain(MethodInvocation lookup) {
  final receiver = lookup.target;
  final test = _testOf(lookup);
  if (receiver == null || test == null) return false;
  return isKnownAt(
    lookup,
    (condition, {required isTrue}) =>
        isTrue &&
        condition is MethodInvocation &&
        condition.methodName.name == 'any' &&
        _sameCode(condition.target, receiver) &&
        _sameCode(_testOf(condition), test),
  );
}

/// The first positional argument of [call], its test.
Expression? _testOf(MethodInvocation call) =>
    switch (call.argumentList.arguments) {
      [final Expression test, ...] => test,
      _ => null,
    };

bool _sameCode(Expression? a, Expression b) =>
    a != null && sameCode(a.unParenthesized, b.unParenthesized);

/// Whether [element] is a member of a collection class of `dart:core` or
/// of `dart:collection`.
bool _isCollectionMember(Element? element) {
  if (element is! MethodElement || element.isStatic) return false;
  final library = element.library;
  return library.isDartCore || library.uri.toString() == 'dart:collection';
}

/// Whether [arguments] give an `orElse` other than the literal `null`.
bool _hasFallback(ArgumentList arguments) => arguments.arguments.any(
  (argument) =>
      argument is NamedArgument &&
      argument.name.lexeme == 'orElse' &&
      argument.argumentExpression.unParenthesized is! NullLiteral,
);
