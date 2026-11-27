import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_coverage.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/gate_details.dart';

/// The box of the gate conditions in the console report of the gate,
/// where the configuration writes one, the gate was given a coverage report
/// or it measured the duplicated code: a title with how many conditions
/// passed, failed and were not judged, a table with a row for each
/// condition, and below it the line coverage by the report and the
/// duplicated code.
///
/// A row names what the condition measures and counts, the share measured,
/// its threshold and its status, and below it why it was not judged, where
/// it was not.
final class ConditionsBlock {
  /// Creates the block of [gate], drawn in [style].
  const ConditionsBlock(this.style, this.gate);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The gate's part of the result the block is of.
  final GateDetails gate;

  /// The box, or `null` where there is no condition, no coverage and no
  /// duplication.
  ConsoleBox? box() {
    final conditions = gate.conditions;
    final coverage = gate.coverage;
    final duplication = gate.duplication;
    if (conditions.isEmpty && coverage == null && duplication == null) {
      return null;
    }
    final measured = [
      if (coverage != null)
        CellRow([
          Span('Line coverage', paint: style.dim),
          Span(coverageLine(coverage)),
        ]),
      if (duplication != null)
        CellRow([
          Span('Duplication', paint: style.dim),
          Span(duplicationLine(duplication)),
        ]),
    ];
    return ConsoleBox('Gate conditions', [
      if (conditions.isEmpty)
        BoxText.of(
          'No condition is written under `assay.gate`.',
          paint: style.dim,
        )
      else
        _table(),
      if (measured.isNotEmpty) ...[
        const BoxGap(),
        ConsoleTable(const [
          TableColumn(''),
          TableColumn('', flexible: true),
        ], measured),
      ],
    ], right: _counts());
  }

  /// The steps that a person takes about the conditions that failed, one
  /// for each, in the order of the conditions: how far to raise or to
  /// lower what each measures, and by how many lines.
  static List<String> stepsOf(GateDetails gate) => [
    for (final condition in gate.conditions)
      if (condition.status == ConditionStatus.failed) stepOf(condition),
  ];

  /// The step that a person takes about [condition], one that failed: how
  /// far to raise what it measures, by how many more covered lines, for a
  /// floor, and how far to lower it, by how many fewer duplicated lines,
  /// for a ceiling.
  static String stepOf(ConditionOutcome condition) {
    final of = switch (condition.on) {
      ConditionTarget.newLines => 'the new lines',
      ConditionTarget.overall => 'the project',
    };
    final lines = condition.linesToChange ?? 0;
    final to = '${condition.metric} of $of to ${condition.threshold}%';
    return switch (condition.bound) {
      ConditionBound.least =>
        'raise the $to '
            '(${lines == 1 ? '1 more line' : '$lines more lines'} covered)',
      ConditionBound.most =>
        'lower the $to '
            '(${lines == 1 ? '1 fewer duplicated line' : '$lines fewer duplicated lines'})',
    };
  }

  /// What the title says: how many conditions are of each status, or that
  /// there is none.
  String _counts() {
    int of(ConditionStatus status) =>
        gate.conditions.where((condition) => condition.status == status).length;
    final counts = [
      for (final (status, word) in const [
        (ConditionStatus.failed, 'failed'),
        (ConditionStatus.passed, 'passed'),
        (ConditionStatus.notJudged, 'not judged'),
      ])
        if (of(status) > 0) '${of(status)} $word',
    ];
    return counts.isEmpty ? 'none' : style.joined(counts);
  }

  /// The table of the conditions: a row for each, with why it was not
  /// judged below it.
  ConsoleTable _table() => ConsoleTable(
    const [
      TableColumn('Condition'),
      TableColumn.right('Share'),
      TableColumn('Threshold'),
      TableColumn('Status'),
    ],
    [
      for (final condition in gate.conditions) ...[
        CellRow([
          Span(nameOf(condition)),
          Span(switch (condition.value) {
            final value? => CoverageBlock.percentText(
              value,
              decimals: condition.decimals,
            ),
            null => '-',
          }),
          Span('${condition.bound.key} ${condition.threshold}%'),
          _statusOf(condition.status),
        ]),
        if (condition.why case final why?)
          TextRow([Span(why, paint: style.dim)], indent: 2),
      ],
    ],
  );

  /// What [condition] measures and counts, as `coverage on the new lines`.
  static String nameOf(ConditionOutcome condition) =>
      ConsoleStyle.shown(switch (condition.on) {
        ConditionTarget.newLines => '${condition.metric} on the new lines',
        ConditionTarget.overall => '${condition.metric} overall',
      });

  Span _statusOf(ConditionStatus status) => switch (status) {
    ConditionStatus.passed => Span('passed', paint: style.green),
    ConditionStatus.failed => Span('failed', paint: style.red),
    ConditionStatus.notJudged => Span('not judged', paint: style.yellow),
  };

  /// The line coverage by the report, and on a change that of the new
  /// lines.
  static String coverageLine(GateCoverage coverage) {
    String share(CoverageCount count) => switch (count.percent) {
      final percent? => ' (${CoverageBlock.percentText(percent)})',
      null => '',
    };
    final total = coverage.project.total;
    final newLines = coverage.newLines;
    return [
      '${total.covered} of ${total.coverable} coverable lines ran'
          '${share(total)}',
      if (newLines != null)
        '${newLines.covered} of ${newLines.coverable} new ones'
            '${share(newLines)}',
      'by the report ${ConsoleStyle.shown(coverage.project.report)}',
    ].join(', ');
  }

  /// The duplicated code of the files the check read, on a change that of
  /// the new lines, and the thresholds of a block.
  static String duplicationLine(GateDuplication duplication) {
    String share(DuplicationCount count) => switch (count.percent) {
      final percent? => ' (${CoverageBlock.percentText(percent)})',
      null => '',
    };
    final total = duplication.project.total;
    final newLines = duplication.newLines;
    final settings = duplication.project.settings;
    return [
      '${total.duplicatedLines} of ${total.codeLines} code lines duplicated'
          '${share(total)}',
      if (newLines != null)
        '${newLines.duplicatedLines} of ${newLines.codeLines} new ones'
            '${share(newLines)}',
      'in blocks of at least ${settings.minTokens} tokens and '
          '${settings.minLines} lines',
    ].join(', ');
  }
}
