import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// The rules that are violated, each with what is said once for it.
final class Legend {
  Legend._(this._byRule);

  /// The legend of [violations], the rules in the order in which
  /// [violations] first names them.
  factory Legend.of(Iterable<ResultViolation> violations) {
    final byRule = <String, LegendEntry>{};
    for (final violation in violations) {
      final entry = byRule[violation.rule];
      byRule[violation.rule] = entry == null
          ? LegendEntry(
              rule: violation.rule,
              tier: violation.tier,
              count: 1,
              message: violation.message,
              howToFix: violation.howToFix,
            )
          : entry.counting(violation);
    }
    return Legend._(byRule);
  }

  final Map<String, LegendEntry> _byRule;

  /// The entries, in the order in which the rules were first named.
  Iterable<LegendEntry> get entries => _byRule.values;

  /// The entry of the rule named [rule], which is violated.
  LegendEntry of(String rule) =>
      _byRule[rule] ?? (throw StateError('No violation names `$rule`.'));
}

/// One violated rule in the legend.
final class LegendEntry {
  /// Creates the entry of one rule.
  const LegendEntry({
    required this.rule,
    required this.tier,
    required this.count,
    required this.message,
    required this.howToFix,
  });

  /// The name of the rule.
  final String rule;

  /// The tier of the rule.
  final Tier tier;

  /// How many violations of the rule there are.
  final int count;

  /// The message every violation of the rule has, or `null` when they
  /// differ in it.
  final String? message;

  /// The how-to-fix text every violation of the rule has, or `null` when
  /// they differ in it.
  final String? howToFix;

  /// This entry with [violation] counted in.
  LegendEntry counting(ResultViolation violation) => LegendEntry(
    rule: rule,
    tier: tier,
    count: count + 1,
    message: message == violation.message ? message : null,
    howToFix: howToFix == violation.howToFix ? howToFix : null,
  );
}
