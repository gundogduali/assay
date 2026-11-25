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
import 'package:assay/src/rules/context_lookups.dart';
import 'package:assay/src/rules/flutter_types.dart';

/// Reports a lookup of an inherited widget, a state or a provided value
/// through a `BuildContext` that is above the widget the lookup means: the
/// widget is built around the lookup, by the same code that holds the
/// context.
///
/// ```dart
/// Widget build(BuildContext context) => Scaffold(
///   body: TextButton(
///     onPressed: () => Scaffold.of(context).openDrawer(),
///     child: const Text('Menu'),
///   ),
/// );
/// ```
///
/// `context` belongs to the widget whose `build` this is, which is above
/// the `Scaffold` it builds; the lookup searches upwards from there and
/// does not find that `Scaffold`. It finds another one further up, or
/// none and throws: `Scaffold.of` of the classic error, `context.read` of
/// a provider created right here, `Theme.of` inside a `Theme` that
/// changes it.
///
/// The lookups are `X.of(context)` and `X.maybeOf(context)` for a class
/// `X`, which mean a widget of `X`, and `dependOnInheritedWidgetOfExactType`,
/// `getInheritedWidgetOfExactType` and `findAncestorWidgetOfExactType` of
/// the context, which mean a widget of their type argument; and, for a
/// provided value of a type `T`: `of<T>(context)` of a class named like a
/// provider, and `read<T>`, `watch<T>` and `select<T, …>` of an extension
/// on the context. A provider means `T` when it is created with `T` as a
/// type argument, or holds such a provider in its `providers`.
///
/// Reported only where the context is a parameter of the code, or the
/// `context` of the `State`, and the widget is created inside that code
/// with the lookup in one of its arguments that hold widgets: a widget, a
/// list of widgets, or a function that builds one. A lookup in another
/// argument, such as `data: Theme.of(context).copyWith(…)` of a `Theme`,
/// runs above the new widget and means the outer one. A context of a
/// builder inside the widget, `Builder(builder: (inner) => …)`, is below
/// it and is not reported.
///
/// A widget made from what the context sees is not reported: one given the
/// context, as `MediaQuery.removePadding(context: context, …)`, or one
/// with the same lookup through it in another argument, as `Theme(data:
/// Theme.of(context).copyWith(…), …)`. It changes what it was made from,
/// and a lookup through the context reads that, often on purpose.
///
/// A violation covers the lookup.
final class LookupThroughOuterContext extends Rule {
  /// Creates the rule.
  const LookupThroughOuterContext();

  @override
  String get name => 'lookup_through_outer_context';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.flutter;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This looks up through a context that is above the widget built '
      'around it, so the lookup does not find that widget.';

  @override
  String get howToFix =>
      'Look it up through a context below the widget, such as the context '
      "of a 'Builder' around this place, or use a value already at hand.";

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final found = <(MethodInvocation, String)>[];
    unit.unit.accept(_Lookups(found));
    return [
      for (final (lookup, widget) in found)
        _naming(violationAt(unit, lookup), widget),
    ];
  }

  /// [general] with a message that names the [widget] that is missed.
  Violation _naming(Violation general, String widget) => Violation(
    rule: general.rule,
    file: general.file,
    range: general.range,
    message:
        "This looks up through a context that is above the '$widget' built "
        'around it, so the lookup does not find that one.',
    howToFix: howToFix,
  );
}

/// Collects each lookup through a context above a widget it means, with
/// the name of that widget's class.
final class _Lookups extends RecursiveAstVisitor<void> {
  _Lookups(this._found);

  final List<(MethodInvocation, String)> _found;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final lookup = ContextLookup.of(node);
    final scope = lookup == null ? null : _scopeOf(lookup.context);
    if (lookup != null && scope != null) {
      final missed = _missedWidget(node, lookup, scope);
      if (missed != null) _found.add((node, missed));
    }
    super.visitMethodInvocation(node);
  }
}

/// The code that holds [context]: the function or method whose parameter
/// it is, or the `State` whose `context` it is; `null` for any other
/// context.
AstNode? _scopeOf(SimpleIdentifier context) {
  final element = context.element;
  if (element is FormalParameterElement) {
    return context.thisOrAncestorMatching(
      (node) =>
          (node is FunctionExpression || node is MethodDeclaration) &&
          _declares(node, element),
    );
  }
  if (element is PropertyAccessorElement &&
      isFlutterMember(element, of: 'State', named: 'context')) {
    return context.thisOrAncestorOfType<ClassDeclaration>();
  }
  return null;
}

bool _declares(AstNode function, FormalParameterElement parameter) {
  final parameters = switch (function) {
    FunctionExpression(:final parameters) => parameters,
    MethodDeclaration(:final parameters) => parameters,
    _ => null,
  };
  return parameters?.parameters.any(
        (declared) => declared.declaredFragment?.element == parameter,
      ) ??
      false;
}

/// The name of the class of a widget that [lookup] means, created between
/// [call] and [scope] with [call] in an argument that holds widgets;
/// `null` where there is none.
String? _missedWidget(
  MethodInvocation call,
  ContextLookup lookup,
  AstNode scope,
) {
  AstNode child = call;
  for (
    var parent = child.parent;
    parent != null && !identical(parent, scope);
    child = parent, parent = parent.parent
  ) {
    final creation = parent.parent;
    if (parent is! ArgumentList || creation is! InstanceCreationExpression) {
      continue;
    }
    final type = creation.staticType;
    if (type is InterfaceType &&
        isFlutterWidget(type) &&
        _holdsWidgets(child) &&
        lookup.means(creation) &&
        !_isMadeFrom(creation, lookup, besides: child)) {
      return type.element.name;
    }
  }
  return null;
}

/// Whether [creation] is made from what the context of [lookup] sees: an
/// argument of it other than [besides] is that context, as
/// `MediaQuery.removePadding(context: context, …)` is given it, or holds
/// the same lookup through it, as `Theme(data: Theme.of(context)
/// .copyWith(…), …)` does. The widget then changes what the context sees,
/// and a lookup through the context reads what it was made from.
bool _isMadeFrom(
  InstanceCreationExpression creation,
  ContextLookup lookup, {
  required AstNode besides,
}) {
  final context = lookup.context.element;
  for (final argument in creation.argumentList.arguments) {
    if (identical(argument, besides)) continue;
    final value = argument.argumentExpression.unParenthesized;
    if (value is SimpleIdentifier && value.element == context) return true;
    final finder = _SameLookups(lookup);
    argument.accept(finder);
    if (finder.found) return true;
  }
  return false;
}

/// Finds a lookup for what one lookup searches, through its context.
final class _SameLookups extends RecursiveAstVisitor<void> {
  _SameLookups(this._lookup);

  final ContextLookup _lookup;

  bool found = false;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final other = ContextLookup.of(node);
    if (other != null && other.isLike(_lookup)) found = true;
    super.visitMethodInvocation(node);
  }
}

/// Whether the parameter that [argument] gives a value holds widgets: a
/// widget, a list of them, or a function that builds one.
bool _holdsWidgets(AstNode argument) {
  if (argument is! Argument) return false;
  final type = argument.correspondingParameter?.type;
  return _isWidgets(type) ||
      (type is FunctionType && _isWidgets(type.returnType));
}

bool _isWidgets(DartType? type) =>
    isFlutterWidget(type) ||
    (type is InterfaceType &&
        type.isDartCoreList &&
        isFlutterWidget(type.typeArguments.firstOrNull));
