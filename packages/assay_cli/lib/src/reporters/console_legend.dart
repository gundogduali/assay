import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/reporters/console_violations.dart';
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

/// The box of the rules of [legend], titled [title], `Rules` or `Checks`,
/// or `null` where it has none: a row for each rule with its tier and the
/// number of its violations, and below it, two columns in, its message
/// and its how-to-fix text where every violation of the rule has the same
/// one. An empty how-to-fix text is no row.
ConsoleBox? legendBox(ConsoleStyle style, Legend legend, String title) {
  if (legend.entries.isEmpty) return null;
  final name = title == 'Rules' ? 'Rule' : 'Check';
  return ConsoleBox(title, [
    ConsoleTable(
      [
        TableColumn(name),
        const TableColumn('Tier'),
        const TableColumn.right('Count'),
      ],
      [
        for (final (index, entry) in legend.entries.indexed) ...[
          if (index > 0) const GapRow(),
          CellRow([
            Span(entry.rule),
            Span(
              entry.tier.name,
              paint: entry.tier == Tier.blocking ? style.red : style.yellow,
            ),
            Span('${entry.count}'),
          ]),
          if (entry.message case final message?)
            TextRow([Span(message)], indent: 2),
          if (entry.howToFix case final howToFix? when howToFix.isNotEmpty)
            TextRow(
              fixSpans(style, howToFix),
              indent: 2,
              hanging: style.arrow.length + 1,
            ),
        ],
      ],
    ),
  ]);
}
