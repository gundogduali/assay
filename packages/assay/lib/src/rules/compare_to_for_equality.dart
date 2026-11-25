import 'package:analysis_server_plugin/edit/change_builder/change_builder.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/precedence.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/source/source_range.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_fix.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';
import 'package:assay/src/rules/statement_unwrapping.dart';
import 'package:assay/src/rules/substituted_text.dart';

/// Reports a test of equality written through `compareTo`:
/// `name.compareTo(other) == 0`, or `!= 0`, with the zero on either side,
/// where `name == other` says the same.
///
/// It says the same only where `compareTo` gives zero exactly for equal
/// values, so the rule judges only a `String`, an `int` or a `BigInt`
/// compared with a value of the same type. A `double` is not judged:
/// `compareTo` gives zero for two NaN values, which `==` calls unequal,
/// and tells `-0.0` from `0.0`, which `==` does not. Neither is a
/// `DateTime`, whose `==` also compares the time zone, nor a `Duration`,
/// nor any other class, which a subclass may give a `compareTo` or an
/// `==` of its own. An `int` compared with a `num` is not judged either.
///
/// A violation covers the comparison. Its fix writes it with `==` or `!=`,
/// the compared value in brackets where it binds less tightly than they
/// do, where no comment stands in the comparison.
final class CompareToForEquality extends Rule {
  /// Creates the rule.
  const CompareToForEquality();

  @override
  String get name => 'compare_to_for_equality';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.recommended;

  @override
  String get message =>
      'This tests equality the long way: for these values compareTo gives '
      'zero exactly when == holds.';

  @override
  String get howToFix => 'Compare the two values with `==` or `!=`.';

  @override
  RuleFix get fix => const RuleFix(
    description: 'Compare with == or !=',
    write: _writeEquality,
    isAvailableAt: _isRewritable,
  );

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final comparisons = <BinaryExpression>[];
    unit.unit.accept(_EqualityThroughCompareTo(comparisons));
    return [
      for (final comparison in comparisons) violationAt(unit, comparison),
    ];
  }
}

/// Collects each test of equality written through `compareTo`.
final class _EqualityThroughCompareTo extends RecursiveAstVisitor<void> {
  _EqualityThroughCompareTo(this._comparisons);

  final List<BinaryExpression> _comparisons;

  @override
  void visitBinaryExpression(BinaryExpression node) {
    if (_compareToIn(node) != null) _comparisons.add(node);
    super.visitBinaryExpression(node);
  }
}

/// The call of `compareTo` that [node] tests against zero for equality,
/// or `null` where it is none the rule judges.
MethodInvocation? _compareToIn(BinaryExpression node) {
  final operator = node.operator.type;
  if (operator != TokenType.EQ_EQ && operator != TokenType.BANG_EQ) {
    return null;
  }
  final left = node.leftOperand.unParenthesized;
  final right = node.rightOperand.unParenthesized;
  if (_isZero(right)) return _judgedCompareTo(left);
  if (_isZero(left)) return _judgedCompareTo(right);
  return null;
}

bool _isZero(Expression expression) =>
    expression is IntegerLiteral && expression.value == 0;

/// [expression] where it is a call of `compareTo` on a `String`, an `int`
/// or a `BigInt` with one value of the same type.
MethodInvocation? _judgedCompareTo(Expression expression) {
  if (expression is! MethodInvocation ||
      expression.methodName.name != 'compareTo' ||
      expression.operator?.lexeme != '.' ||
      expression.isCascaded) {
    return null;
  }
  final receiver = expression.target?.staticType;
  final arguments = expression.argumentList.arguments;
  if (receiver is! InterfaceType ||
      !_isJudgedType(receiver) ||
      arguments.length != 1 ||
      arguments.single is NamedArgument) {
    return null;
  }
  final argument = arguments.single.argumentExpression.staticType;
  return argument == receiver ? expression : null;
}

/// Whether [type] is one whose `compareTo` gives zero exactly for equal
/// values, and which no class can extend or implement.
bool _isJudgedType(InterfaceType type) =>
    type.nullabilitySuffix == NullabilitySuffix.none &&
    (type.isDartCoreString ||
        type.isDartCoreInt ||
        (type.element.name == 'BigInt' && type.element.library.isDartCore));

/// The comparison of the violation at [site] with its call of `compareTo`,
/// or `null` where there is none to fix.
(BinaryExpression, MethodInvocation)? _comparisonAt(FixSite site) {
  final node = site.unit.unit.nodeCovering(
    offset: site.offset,
    length: site.length,
  );
  if (node is! BinaryExpression ||
      node.offset != site.offset ||
      node.length != site.length ||
      hasCommentBetween(node.beginToken.next ?? node.endToken, node.endToken)) {
    return null;
  }
  final call = _compareToIn(node);
  return call == null ? null : (node, call);
}

bool _isRewritable(FixSite site) => _comparisonAt(site) != null;

void _writeEquality(FixSite site, DartFileEditBuilder builder) {
  final comparison = _comparisonAt(site);
  final receiver = comparison?.$2.target;
  if (comparison == null || receiver == null) return;
  final (node, call) = comparison;
  final content = site.unit.content;
  final argument = call.argumentList.arguments.single.argumentExpression;
  final argumentText = content.substring(argument.offset, argument.end);
  final text =
      '${content.substring(receiver.offset, receiver.end)} '
      '${node.operator.lexeme} '
      '${argument.precedence > Precedence.equality ? argumentText : '($argumentText)'}';
  builder.addSimpleReplacement(
    SourceRange(node.offset, node.length),
    substitutedText(node, text, Precedence.equality),
  );
}
