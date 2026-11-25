import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/list_item_deletion.dart';
import 'package:assay/src/rules/substituted_text.dart';

/// Reports a filter of an iterable that is only asked whether anything
/// passed it: `items.where(test).isNotEmpty`, which `items.any(test)`
/// says, and `items.where(test).isEmpty`, which is `!items.any(test)`.
///
/// The two read the elements in the same order and stop at the first that
/// passes the test, so the call says the same in one step and makes no
/// lazy iterable on the way.
///
/// Only a `where` and an `isEmpty` or `isNotEmpty` that the Dart libraries
/// declare count, on a value whose static type is an `Iterable`, both read
/// with `.`: a `?.`, a cascade, a filter in brackets and a `where` with
/// type arguments are not reported. A `Stream` has a `where` and an
/// `isEmpty` of its own, which give a stream and a future, and is not
/// looked at.
///
/// A violation covers the expression from the filtered value on. Its fix
/// writes `any` for `isNotEmpty`; for `isEmpty` it writes `every` with
/// the test without its `!` where the test is a function literal that
/// gives a negation, and `!` before `any` otherwise. It is not offered
/// where a comment stands in the expression.
final class WhereTestedForEmptiness extends Rule {
  /// Creates the rule.
  const WhereTestedForEmptiness();

  @override
  String get name => 'where_tested_for_emptiness';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This filters the elements only to ask whether any passed, which any '
      'or every asks directly.';

  @override
  String get howToFix =>
      "Call 'any' with the test, or 'every' with its negation, on the "
      'elements themselves.';

  @override
  RuleFix get fix => const RuleFix(
    description: "Call 'any' or 'every'",
    write: _rewrite,
    isAvailableAt: _isRewritable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final tests = <PropertyAccess>[];
    unit.unit.accept(_EmptinessTests(tests));
    return [for (final test in tests) violationAt(unit, test)];
  }
}

/// Collects each emptiness test of a filter.
final class _EmptinessTests extends RecursiveAstVisitor<void> {
  _EmptinessTests(this._tests);

  final List<PropertyAccess> _tests;

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (_filterOf(node) != null) _tests.add(node);
    super.visitPropertyAccess(node);
  }
}

/// The `where` call that [node] tests for emptiness, or `null` where
/// [node] is anything else.
MethodInvocation? _filterOf(PropertyAccess node) {
  final property = node.propertyName;
  if (node.isCascaded ||
      node.operator.type != TokenType.PERIOD ||
      !const {'isEmpty', 'isNotEmpty'}.contains(property.name) ||
      !_isDeclaredInDart(property.element)) {
    return null;
  }
  return switch (node.target) {
    final MethodInvocation filter when _isPlainWhere(filter) => filter,
    _ => null,
  };
}

/// Whether [filter] is a `where` of the Dart libraries on an iterable,
/// read with `.` and given one test and no type arguments.
bool _isPlainWhere(MethodInvocation filter) {
  final arguments = filter.argumentList.arguments;
  final operator = filter.operator;
  final filtered = filter.target;
  return filter.methodName.name == 'where' &&
      operator != null &&
      operator.type == TokenType.PERIOD &&
      filter.typeArguments == null &&
      arguments.length == 1 &&
      arguments.single is! NamedArgument &&
      filtered != null &&
      _isIterable(filtered.staticType) &&
      _isDeclaredInDart(filter.methodName.element);
}

/// Whether [element] is declared in a library of the Dart SDK.
bool _isDeclaredInDart(Element? element) =>
    element?.library?.uri.isScheme('dart') ?? false;

/// Whether [type] is the `Iterable` of `dart:core` or implements it.
bool _isIterable(DartType? type) =>
    type is InterfaceType &&
    (type.isDartCoreIterable ||
        type.allSupertypes.any((supertype) => supertype.isDartCoreIterable));

/// The text the fix writes in place of [test], whose filter is [filter],
/// in [content].
String _replacementOf(
  PropertyAccess test,
  MethodInvocation filter,
  String content,
) {
  final filtered = filter.target;
  final receiver = filtered == null
      ? ''
      : content.substring(filtered.offset, filtered.end);
  final argument = filter.argumentList.arguments.single.argumentExpression;
  final argumentText = content.substring(argument.offset, argument.end);
  if (test.propertyName.name == 'isNotEmpty') {
    return '$receiver.any($argumentText)';
  }
  if (_negationGivenBy(argument) case final negation?) {
    final kept =
        content.substring(argument.offset, negation.operator.offset) +
        content.substring(negation.operand.offset, argument.end);
    return '$receiver.every($kept)';
  }
  return substitutedText(test, '!$receiver.any($argumentText)', .prefix);
}

/// The `!` that the function literal [argument] gives as its value, or
/// `null` where [argument] is no function literal of an arrow that gives
/// one.
PrefixExpression? _negationGivenBy(Expression argument) {
  if (argument is! FunctionExpression) return null;
  final body = argument.body;
  if (body is! ExpressionFunctionBody) return null;
  final given = body.expression;
  return given is PrefixExpression && given.operator.type == TokenType.BANG
      ? given
      : null;
}

/// The test of the violation at [site] with its filter, or `null` where
/// it is no such test or a comment stands in it.
(PropertyAccess, MethodInvocation)? _testAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! PropertyAccess || node.offset != site.offset) return null;
  final filter = _filterOf(node);
  if (filter == null || hasCommentInside(node.sourceRange, node.beginToken)) {
    return null;
  }
  return (node, filter);
}

bool _isRewritable(FixSite site) => _testAt(site) != null;

void _rewrite(FixSite site, DartFileEditBuilder builder) {
  if (_testAt(site) case (final test, final filter)) {
    builder.addSimpleReplacement(
      test.sourceRange,
      _replacementOf(test, filter, site.unit.content),
    );
  }
}
