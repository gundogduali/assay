import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/syntactic_entity.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/caught_errors.dart';
import 'package:assay/src/rules/test_side.dart';
import 'package:assay/src/rules/violation_messages.dart';

/// The members of the types of `dart:core` whose only effect is the new
/// value they return, by the type that declares them.
const Map<String, Set<String>> _givingNewValues = {
  'String': {
    'trim',
    'trimLeft',
    'trimRight',
    'toUpperCase',
    'toLowerCase',
    'replaceAll',
    'replaceFirst',
    'replaceAllMapped',
    'replaceFirstMapped',
    'replaceRange',
    'padLeft',
    'padRight',
    'substring',
  },
  'num': _ofNumbers,
  'int': _ofNumbers,
  'double': _ofNumbers,
  'DateTime': {'add', 'subtract', 'toLocal', 'toUtc'},
  'Iterable': _lazy,
  'List': _lazy,
  'Set': _lazy,
};

/// The members of the numbers of `dart:core` that give a new number.
const _ofNumbers = {
  'abs',
  'round',
  'floor',
  'ceil',
  'truncate',
  'clamp',
  'toDouble',
  'toInt',
  'remainder',
};

/// The members of an iterable of `dart:core` that give a lazy iterable,
/// which runs nothing until it is read.
const _lazy = {
  'where',
  'map',
  'expand',
  'whereType',
  'skip',
  'take',
  'skipWhile',
  'takeWhile',
  'followedBy',
  'cast',
};

/// Reports a call whose only effect is the new value it returns, where that
/// value is dropped, so that the call does nothing: `name.trim();`,
/// `start.add(day);`, `items.map(save);`.
///
/// Such a call is one of the members of the types of `dart:core` that
/// leave the value they are called on as it was and return a new one, the
/// trimmed text, the later date, the rounded number, or a lazy iterable of
/// an iterable, whose callback runs only once it is read: `where`, `map`,
/// `expand`, `whereType`, `skip`, `take`, `skipWhile`, `takeWhile`,
/// `followedBy` and `cast`, also as another library of the SDK declares
/// them for an iterable of its own, such as a `ListBase` or a `ListQueue`.
/// A method named `copyWith` of any type, also one called through a getter
/// of that name, as a generated `copyWith` is, counts as well where it
/// returns a value that is not a future.
///
/// The value is dropped where the call is an expression statement or an
/// updater of a `for` loop. A value used in any way, assigned, returned,
/// passed, awaited or read on, and a section of a cascade are left alone,
/// and so are `toList` and `toSet`, which run the iterable, and the
/// members of the other types: the SDK reports the dropped result of a
/// method marked `@useResult` itself. A call in the body of a `try` that
/// has a `catch` clause is left alone, since it may be made to see whether
/// it throws, and so is the whole test side of a project.
///
/// A violation covers the call, or the name of its member where the call
/// spans more than one line, and names the member.
final class DiscardedNewValue extends Rule {
  /// Creates the rule.
  const DiscardedNewValue();

  @override
  String get name => 'discarded_new_value';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'The result of this call is dropped, so the call changes nothing: it '
      'returns a new value and leaves the one it is called on as it was.';

  @override
  String get howToFix =>
      'Assign the result, or remove the call; to run a callback for each '
      'element, write a for loop.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    if (TestSide.holdsLibraryOf(unit)) return const [];
    final calls = <(Expression, String)>[];
    unit.unit.accept(_DroppedValues(calls));
    return [
      for (final (call, member) in calls)
        saying(
          violationAt(unit, _placeOf(call, unit)),
          message: _messageFor(member),
          howToFix: howToFix,
        ),
    ];
  }

  /// What a violation at [call] covers: the call where it stands on one
  /// line, and the name of its member otherwise.
  static SyntacticEntity _placeOf(Expression call, ResolvedUnit unit) {
    final lines = unit.lineInfo;
    if (lines.getLocation(call.offset).lineNumber ==
        lines.getLocation(call.end).lineNumber) {
      return call;
    }
    return switch (call) {
      MethodInvocation(:final methodName) => methodName,
      FunctionExpressionInvocation(:final function) => switch (function) {
        PropertyAccess(:final propertyName) => propertyName,
        PrefixedIdentifier(:final identifier) => identifier,
        _ => function,
      },
      _ => call,
    };
  }

  static String _messageFor(String member) => _lazy.contains(member)
      ? "The result of '$member' is dropped, so this call does nothing: it "
            'gives a lazy iterable, which runs nothing until it is read.'
      : "The result of '$member' is dropped, so this call changes nothing: "
            'it returns a new value and leaves the one it is called on as it '
            'was.';
}

/// Collects each call whose new value is dropped, with the name of its
/// member.
final class _DroppedValues extends RecursiveAstVisitor<void> {
  _DroppedValues(this._calls);

  final List<(Expression, String)> _calls;

  @override
  void visitExpressionStatement(ExpressionStatement node) {
    _judge(node.expression);
    super.visitExpressionStatement(node);
  }

  @override
  void visitForPartsWithDeclarations(ForPartsWithDeclarations node) {
    node.updaters.forEach(_judge);
    super.visitForPartsWithDeclarations(node);
  }

  @override
  void visitForPartsWithExpression(ForPartsWithExpression node) {
    node.updaters.forEach(_judge);
    super.visitForPartsWithExpression(node);
  }

  @override
  void visitForPartsWithPattern(ForPartsWithPattern node) {
    node.updaters.forEach(_judge);
    super.visitForPartsWithPattern(node);
  }

  void _judge(Expression dropped) {
    final call = dropped.unParenthesized;
    final member = switch (call) {
      MethodInvocation(:final methodName) =>
        _givesNewValue(methodName.element, call.staticType)
            ? methodName.name
            : null,
      FunctionExpressionInvocation(:final function) =>
        _isCopyWithGetter(function) && _isValue(call.staticType)
            ? 'copyWith'
            : null,
      _ => null,
    };
    if (member != null && !isTriedAround(call)) _calls.add((call, member));
  }
}

/// Whether [method], called for a value of type [returned], only gives a
/// new value: a member of a type of `dart:core` that does, a lazy member
/// of an iterable of another library of the SDK, or a `copyWith` that
/// returns a value.
bool _givesNewValue(Element? method, DartType? returned) {
  if (method is! MethodElement) return false;
  final name = method.name;
  if (name == 'copyWith') return _isValue(returned);
  final owner = method.enclosingElement;
  final library = owner?.library;
  if (owner == null || library == null || !library.isInSdk) return false;
  if (library.isDartCore) {
    return _givingNewValues[owner.name]?.contains(name) ?? false;
  }
  return _lazy.contains(name) &&
      owner is InterfaceElement &&
      _isIterable(owner);
}

/// Whether the objects of [owner] are iterables of `dart:core`.
bool _isIterable(InterfaceElement owner) =>
    owner.thisType.allSupertypes.any((type) => type.isDartCoreIterable);

/// Whether [function], the function of a call, is a getter named
/// `copyWith` that gives an object to call, as a generated `copyWith` is.
bool _isCopyWithGetter(Expression function) => switch (function) {
  PropertyAccess(:final propertyName) => propertyName.name == 'copyWith',
  PrefixedIdentifier(:final identifier) => identifier.name == 'copyWith',
  SimpleIdentifier(:final name) => name == 'copyWith',
  _ => false,
};

/// Whether [type], the type of what a call returns, is a value that is not
/// a future: neither `void`, `Null` nor `Never`, nor of a type the call
/// could not be resolved to.
bool _isValue(DartType? type) =>
    type != null &&
    type is! VoidType &&
    type is! NeverType &&
    type is! DynamicType &&
    type is! InvalidType &&
    !type.isDartCoreNull &&
    !type.isDartAsyncFuture &&
    !type.isDartAsyncFutureOr;
