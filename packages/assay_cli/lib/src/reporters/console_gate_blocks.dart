import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/reporters/console_conditions.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The blocks and the lines of the console report that only a result of
/// the gate has, or a result judged against a baseline: the baseline of
/// the project judgement, what the change added to the baseline, the new
/// suppressions, the new coverage-ignore comments, the configuration
/// changes and the gate conditions, and below the verdict what to do next,
/// what the run removed from the baseline and the closing line of the
/// project judgement.
final class ConsoleGateBlocks {
  /// Creates the blocks, drawn in [style].
  const ConsoleGateBlocks(this.style);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The blocks of [result] that only a result of the gate has, above the
  /// verdict, in this order: the baseline of the project judgement, the
  /// entries added to the baseline, the new suppressions, the new
  /// coverage-ignore comments, the configuration changes and the gate
  /// conditions with the line coverage. None for any other result, and
  /// none that would be empty.
  List<String> blocksOf(AssayResult result) => switch (result.gate) {
    null => const [],
    final gate => [
      ?baselineOfTheProject(result),
      ?baselineGrowth(gate),
      ?newSuppressions(gate),
      ?newCoverageIgnores(gate),
      ?configurationChanges(gate),
      ?ConditionsBlock(style, gate).block(),
    ],
  };

  /// The block on the baseline of the project judgement of the gate, or
  /// `null` for any other result and where no baseline was consulted: the
  /// size of the baseline, what the run removed from it, and its growth.
  /// The growth is the number of entries added since the commit before the
  /// one that is checked out, and the growth records of the baseline file
  /// where there is no such commit.
  String? baselineOfTheProject(AssayResult result) {
    final baseline = result.baseline;
    if (baseline == null || !_isProjectJudgement(result)) return null;
    final since = baseline.sincePreviousCommit;
    return [
      '${style.bold('Baseline')}  '
          '${style.chip(_entries(baseline.size))}',
      '  removed in this run: ${switch (baseline.removedNow) {
        0 => 'none',
        1 => '1 entry that no longer matches',
        final removed => '$removed entries that no longer match',
      }}',
      if (since != null)
        '  added since the previous commit '
            '${ConsoleStyle.shown(ConsoleStyle.shortCommit(since.commit))}: '
            '${since.added == 0 ? 'none' : _entries(since.added)}'
      else if (baseline.growth.isEmpty)
        '  growth records: none'
      else ...[
        '  growth records:',
        ...rowsOfGrowthRecords(baseline.growth, indent: '    '),
      ],
    ].join('\n');
  }

  /// Whether [result] is the project judgement of the gate.
  static bool _isProjectJudgement(AssayResult result) =>
      result.gate != null && result.scope == ResultScope.project;

  /// [count] entries, as `1 entry` or `3 entries`.
  static String _entries(int count) =>
      count == 1 ? '1 entry' : '$count entries';

  /// The block of the entries added to the baseline, each under its growth
  /// record, or `null` when there is none: those the change added, on a
  /// change, and in the project judgement those added since the commit before
  /// the one that is checked out.
  String? baselineGrowth(GateDetails gate) {
    if (gate.baselineGrowth.isEmpty) return null;
    return [
      _titled('Baseline growth', gate.baselineGrowth.length),
      for (final (:record, :entries) in growthByRecord(
        gate.baselineGrowth,
        gate.growthRecords,
      )) ...[
        '  $record',
        for (final entry in entries) '    ${growthEntryText(entry)}',
      ],
    ].join('\n');
  }

  /// The block of the suppressions the change added, by file, or `null`
  /// when there is none.
  String? newSuppressions(GateDetails gate) {
    if (gate.newSuppressions.isEmpty) return null;
    final byFile = <String, List<Suppression>>{};
    for (final added in sortedByKey(
      gate.newSuppressions,
      (added) => added.file,
    )) {
      (byFile[added.file] ??= []).add(added.suppression);
    }
    return [
      _titled('New suppressions', gate.newSuppressions.length),
      for (final MapEntry(key: file, value: inFile) in byFile.entries) ...[
        '  ${ConsoleStyle.shown(file)}',
        for (final suppression
            in inFile..sort((a, b) => a.line.compareTo(b.line)))
          '    ${suppressionText(suppression)}',
      ],
    ].join('\n');
  }

  /// The block of the coverage-ignore comments the change added, by file,
  /// or `null` when there is none. They fail nothing.
  String? newCoverageIgnores(GateDetails gate) {
    if (gate.newCoverageIgnores.isEmpty) return null;
    final byFile = <String, List<CoverageIgnore>>{};
    for (final added in sortedByKey(
      gate.newCoverageIgnores,
      (added) => added.file,
    )) {
      (byFile[added.file] ??= []).add(added.ignore);
    }
    return [
      _titled('New coverage-ignore comments', gate.newCoverageIgnores.length),
      for (final MapEntry(key: file, value: inFile) in byFile.entries) ...[
        '  ${ConsoleStyle.shown(file)}',
        for (final ignore in inFile..sort((a, b) => a.line.compareTo(b.line)))
          '    ${coverageIgnoreText(ignore)}',
      ],
    ].join('\n');
  }

  /// The block of the changes the change made to the configuration, or
  /// `null` when there is none.
  String? configurationChanges(GateDetails gate) {
    if (gate.configurationChanges.isEmpty) return null;
    return [
      _titled('Configuration changes', gate.configurationChanges.length),
      for (final change in gate.configurationChanges)
        '  ${configurationChangeText(change, arrow: style.arrow)}',
    ].join('\n');
  }

  /// The line that heads a block of the gate: [title] and [count].
  String _titled(String title, int count) =>
      '${style.bold(title)}  ${style.chip('$count')}';

  /// The one line that says what to do about a judgement that fails, or
  /// `null` for one that passes.
  List<String>? next(AssayResult result) => switch (nextOf(result)) {
    null => null,
    (:final what, :final command) => style.wrapped(
      '$what, then run `$command` again.',
      first: '  Next: ',
    ),
  };

  /// What to do about [result], a judgement that fails, and the command
  /// that judges again once it is done, or `null` for one that passes.
  static ({String what, String command})? nextOf(AssayResult result) {
    final reasons = result.failedBecause;
    if (reasons.isEmpty) return null;
    final what = switch (reasons.contains(FailureReason.configurationError)) {
      // Nothing was judged, so there is nothing else to name; and nothing in
      // a file of the project is wrong when its packages were not fetched.
      true when result.configuration.packagesNotFetched =>
        'fetch the packages of the project with `flutter pub get` or `dart '
            'pub get` (the package `${Preset.package}`, which holds the '
            'presets, cannot be resolved)',
      true => 'correct the configuration errors',
      false => _steps(result).join(' and '),
    };
    final report = result.gate?.coverage?.project.report;
    final command = [
      'assay ${result.command}',
      if (result.scope == ResultScope.changed) '--scope changed',
      ...?result.gate?.run.sinceOptions.map(_asWord),
      if (report != null) '--coverage ${_asWord(report)}',
      if (result.gate?.run.askedForDuplication ?? false) '--duplication',
    ].join(' ');
    return (what: what, command: command);
  }

  /// What is to be done about the ways in which [result] fails under a
  /// configuration that is not in error, in the order it is done in. A
  /// failed gate condition says how far to raise what it measures.
  static List<String> _steps(AssayResult result) {
    final reasons = result.failedBecause;
    final conditionSteps = switch (result.gate) {
      final gate? => ConditionsBlock.stepsOf(gate),
      null => const <String>[],
    };
    final toFix = [
      if (reasons.contains(FailureReason.compileError)) 'the compile errors',
      if (reasons.contains(FailureReason.blockingViolation))
        'the blocking violations',
    ];
    return [
      if (toFix.isNotEmpty) 'fix ${toFix.join(' and ')}',
      if (reasons.contains(FailureReason.baselineGrowth))
        'remove the entries added to the baseline',
      if (reasons.contains(FailureReason.gateCondition))
        ...conditionSteps.isEmpty
            ? const ['meet the gate conditions']
            : conditionSteps,
    ];
  }

  /// [word], a word of a command, as a shell takes it as one word: in
  /// single quotes where it holds anything but the characters of a plain
  /// path or name.
  static String _asWord(String word) =>
      RegExp(r'^[A-Za-z0-9_./:@%+=,^~-]+$').hasMatch(word)
      ? word
      : "'${word.replaceAll("'", r"'\''")}'";

  /// The line that says what the run removed from the baseline, or `null`
  /// when it removed nothing: the run changed a file of the project. The
  /// project judgement of the gate says it in its block on the baseline.
  List<String>? removedFromBaseline(AssayResult result) {
    final baseline = result.baseline;
    if (baseline == null ||
        baseline.removedNow == 0 ||
        _isProjectJudgement(result)) {
      return null;
    }
    final entries = baseline.removedNow == 1
        ? '1 entry that no longer matches'
        : '${baseline.removedNow} entries that no longer match';
    return style.wrapped(
      'Removed $entries from ${baseline.file}.',
      first: '  ',
      paint: style.dim,
    );
  }

  /// The line the project judgement of the gate closes with, or `null` for
  /// any other result.
  List<String>? closing(AssayResult result) => _isProjectJudgement(result)
      ? style.wrapped(projectJudgementClosing, first: '  ', paint: style.dim)
      : null;
}

/// The rows of [records], growth records of a baseline file: each with its
/// sequence number, its time and the number of entries added, behind
/// [indent].
List<String> rowsOfGrowthRecords(
  List<BaselineGrowthRecord> records, {
  String indent = '  ',
}) {
  final width = records
      .map((record) => '${record.seq}'.length)
      .fold(0, (widest, width) => width > widest ? width : widest);
  return [
    for (final record in records)
      '$indent${'${record.seq}'.padLeft(width)}  '
          '${growthTimeText(record.at)}  ${record.added} added',
  ];
}
