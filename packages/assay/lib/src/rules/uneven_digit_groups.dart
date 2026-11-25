import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:assay/src/configuration/configuration.dart' show Preset;
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:assay/src/rule_core/violation.dart';

/// Reports a number literal whose digit separators cut its digits into
/// groups of different sizes: `1_000_00`, `0xFF_FF_FFF`, `3.141_59_2`. A
/// reader takes the groups to be thousands, bytes or whatever the
/// regular size says, and misreads the value.
///
/// The digits before the point are grouped from the point leftwards:
/// every group but the first has one size, and the first is not longer.
/// The digits after the point are grouped from the point rightwards in
/// the same way, so only the last group may be shorter. A hexadecimal
/// literal is all digits before the point; an exponent is not judged. A
/// run of separators counts as one, so `1__000` is even.
///
/// A grouping of a numbering that is uneven on purpose, such as lakhs
/// and crores (`10_00_000`) or a date (`2024_01_15`), is reported as
/// well; such a literal suppresses the rule with its reason.
///
/// A violation covers the literal. There is no fix: which grouping was
/// meant is not known.
final class UnevenDigitGroups extends Rule {
  /// Creates the rule.
  const UnevenDigitGroups();

  @override
  String get name => 'uneven_digit_groups';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  Preset get lowestPreset => Preset.strict;

  @override
  String get message =>
      'The separators of this number cut its digits into groups of '
      'different sizes, which misleads more than it helps.';

  @override
  String get howToFix =>
      'Group the digits in groups of one size, counted from the point, or '
      'write them without separators.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    final literals = <Token>[];
    unit.unit.accept(_UnevenLiterals(literals));
    return [for (final literal in literals) violationAt(unit, literal)];
  }
}

/// Collects each number literal whose digit groups are uneven.
final class _UnevenLiterals extends RecursiveAstVisitor<void> {
  _UnevenLiterals(this._literals);

  final List<Token> _literals;

  @override
  void visitIntegerLiteral(IntegerLiteral node) {
    if (hasUnevenDigitGroups(node.literal.lexeme)) _literals.add(node.literal);
  }

  @override
  void visitDoubleLiteral(DoubleLiteral node) {
    if (hasUnevenDigitGroups(node.literal.lexeme)) _literals.add(node.literal);
  }
}

/// Whether the digit separators of the number literal [lexeme] cut its
/// digits into uneven groups.
bool hasUnevenDigitGroups(String lexeme) {
  if (!lexeme.contains('_')) return false;
  final lower = lexeme.toLowerCase();
  if (lower.startsWith('0x')) return !_isEvenFromRight(lower.substring(2));
  final exponent = lower.indexOf('e');
  final mantissa = exponent < 0 ? lower : lower.substring(0, exponent);
  final point = mantissa.indexOf('.');
  if (point < 0) return !_isEvenFromRight(mantissa);
  final whole = mantissa.substring(0, point);
  final fraction = mantissa.substring(point + 1);
  return !_isEvenFromRight(whole) ||
      !_isEvenFromRight(fraction.split('').reversed.join());
}

/// Whether the groups of [digits] are even counted from the right: every
/// group but the first has the size of the last, and the first is not
/// longer.
bool _isEvenFromRight(String digits) {
  final groups = digits.split(_separators);
  if (groups.length < 2) return true;
  final size = groups.last.length;
  return groups.first.length <= size &&
      groups.skip(1).every((group) => group.length == size);
}

final _separators = RegExp('_+');
