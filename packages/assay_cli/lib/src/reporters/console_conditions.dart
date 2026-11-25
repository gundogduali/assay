import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/reporters/console_coverage.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/gate_details.dart';

/// The block of the gate conditions in the console report of the gate,
/// where the configuration writes one, the gate was given a coverage report
/// or it measured the duplicated code: a heading with how many conditions
/// passed, failed and were not judged, a row for each condition, a line
/// with the line coverage by the report, and a line with the duplicated
/// code.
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

  /// The block, or `null` where there is no condition, no coverage and no
  /// duplication.
  String? block() {
    final conditions = gate.conditions;
    final coverage = gate.coverage;
    final duplication = gate.duplication;
    if (conditions.isEmpty && coverage == null && duplication == null) {
      return null;
    }
    return [
      '${style.bold('Gate conditions')}  ${style.chip(_chip())}',
      if (conditions.isEmpty)
        style.dim('  No condition is written under `assay.gate`.'),
      ..._rows(),
      if (coverage != null)
        ...style.wrapped(
          'Line coverage: ${coverageLine(coverage)}',
          first: '  ',
          rest: '    ',
        ),
      if (duplication != null)
        ...style.wrapped(
          'Duplication: ${duplicationLine(duplication)}',
          first: '  ',
          rest: '    ',
        ),
    ].join('\n');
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

  /// What the heading says: how many conditions are of each status, or
  /// that there is none.
  String _chip() {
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

  /// The row of each condition, its columns set under each other, with why
  /// it was not judged below it.
  List<String> _rows() {
    final conditions = gate.conditions;
    final names = [for (final condition in conditions) nameOf(condition)];
    final values = [
      for (final condition in conditions)
        switch (condition.value) {
          final value? => CoverageBlock.percentText(
            value,
            decimals: condition.decimals,
          ),
          null => '-',
        },
    ];
    final thresholds = [
      for (final condition in conditions)
        '${condition.bound.key} ${condition.threshold}%',
    ];
    int widest(List<String> texts) =>
        texts.fold(0, (wide, text) => text.length > wide ? text.length : wide);
    return [
      for (final (index, condition) in conditions.indexed) ...[
        '  ${names[index].padRight(widest(names))}  '
            '${values[index].padRight(widest(values))}  '
            '${thresholds[index].padRight(widest(thresholds))}  '
            '${_statusOf(condition.status)}',
        if (condition.why case final why?)
          ...style.wrapped(why, first: '    ', paint: style.dim),
      ],
    ];
  }

  /// What [condition] measures and counts, as `coverage on the new lines`.
  static String nameOf(ConditionOutcome condition) =>
      ConsoleStyle.shown(switch (condition.on) {
        ConditionTarget.newLines => '${condition.metric} on the new lines',
        ConditionTarget.overall => '${condition.metric} overall',
      });

  String _statusOf(ConditionStatus status) => switch (status) {
    ConditionStatus.passed => style.green('passed'),
    ConditionStatus.failed => style.red('failed'),
    ConditionStatus.notJudged => style.yellow('not judged'),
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
