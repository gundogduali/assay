import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_conditions.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The boxes and the lines of the console report that only a result of
/// the gate has, or a result judged against a baseline: the baseline of
/// the project judgement, what the change added to the baseline, the new
/// suppressions, the new coverage-ignore comments, the configuration
/// changes and the gate conditions, and in the verdict what to do next,
/// what the run removed from the baseline and the closing line of the
/// project judgement.
final class ConsoleGateBlocks {
  /// Creates the boxes, drawn in [style].
  const ConsoleGateBlocks(this.style);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The boxes of [result] that only a result of the gate has, above the
  /// verdict, in this order: the baseline of the project judgement, the
  /// entries added to the baseline, the new suppressions, the new
  /// coverage-ignore comments, the configuration changes and the gate
  /// conditions with the line coverage. None for any other result, and
  /// none that would be empty.
  List<ConsoleBox> boxesOf(AssayResult result) => switch (result.gate) {
    null => const [],
    final gate => [
      ?baselineOfTheProject(result),
      ?baselineGrowth(gate),
      ?newSuppressions(gate),
      ?newCoverageIgnores(gate),
      ?configurationChanges(gate),
      ?ConditionsBlock(style, gate).box(),
    ],
  };

  /// The box on the baseline of the project judgement of the gate, or
  /// `null` for any other result and where no baseline was consulted: the
  /// size of the baseline, what the run removed from it, and its growth.
  /// The growth is the number of entries added since the commit before the
  /// one that is checked out, and the growth records of the baseline file
  /// where there is no such commit.
  ConsoleBox? baselineOfTheProject(AssayResult result) {
    final baseline = result.baseline;
    if (baseline == null || !_isProjectJudgement(result)) return null;
    final since = baseline.sincePreviousCommit;
    final growth = baseline.growth;
    return ConsoleBox('Baseline', [
      ConsoleTable(_fieldColumns, [
        _field('Removed in this run', switch (baseline.removedNow) {
          0 => 'none',
          1 => '1 entry that no longer matches',
          final removed => '$removed entries that no longer match',
        }),
        if (since != null)
          _field('Added since', _addedSince(since))
        else if (growth.isEmpty)
          _field('Growth records', 'none'),
      ]),
      if (since == null && growth.isNotEmpty) ...[
        const BoxGap(),
        growthRecordTable(growth),
      ],
    ], right: _entries(baseline.size));
  }

  /// What the baseline gained [since] the commit before the one that is
  /// checked out.
  static String _addedSince(BaselineGrowthSince since) =>
      'the previous commit ${ConsoleStyle.shortCommit(since.commit)}: '
      '${since.added == 0 ? 'none' : _entries(since.added)}';

  /// Whether [result] is the project judgement of the gate.
  static bool _isProjectJudgement(AssayResult result) =>
      result.gate != null && result.scope == ResultScope.project;

  /// [count] entries, as `1 entry` or `3 entries`.
  static String _entries(int count) =>
      count == 1 ? '1 entry' : '$count entries';

  /// The box of the entries added to the baseline, each under its growth
  /// record, or `null` when there is none: those the change added, on a
  /// change, and in the project judgement those added since the commit
  /// before the one that is checked out.
  ConsoleBox? baselineGrowth(GateDetails gate) {
    if (gate.baselineGrowth.isEmpty) return null;
    final byRecord = growthByRecord(gate.baselineGrowth, gate.growthRecords);
    return ConsoleBox('Baseline growth', [
      ConsoleTable(
        const [TableColumn('File'), TableColumn('Rule')],
        [
          for (final (index, (:record, :entries)) in byRecord.indexed) ...[
            if (index > 0) const GapRow(),
            TextRow([Span(record, paint: style.bold)]),
            for (final entry in entries)
              CellRow([Span(entry.file), Span(entry.rule)]),
          ],
        ],
      ),
    ], right: _entries(gate.baselineGrowth.length));
  }

  /// The box of the suppressions the change added, by file, or `null`
  /// when there is none.
  ConsoleBox? newSuppressions(GateDetails gate) {
    if (gate.newSuppressions.isEmpty) return null;
    final byFile = <String, List<Suppression>>{};
    for (final added in sortedByKey(
      gate.newSuppressions,
      (added) => added.file,
    )) {
      (byFile[added.file] ??= []).add(added.suppression);
    }
    return ConsoleBox(
      'New suppressions',
      [
        ConsoleTable(
          const [
            TableColumn.right('Line'),
            TableColumn('Form'),
            TableColumn('Codes'),
            TableColumn('Justification'),
          ],
          _byFile(
            byFile,
            (inFile) => [
              for (final suppression
                  in inFile..sort((a, b) => a.line.compareTo(b.line)))
                CellRow([
                  Span('${suppression.line}'),
                  Span(suppressionFormText(suppression)),
                  Span(suppression.codes.join(', ')),
                  Span(justificationText(suppression)),
                ]),
            ],
          ),
        ),
      ],
      right: _inFiles(gate.newSuppressions.length, byFile.length),
    );
  }

  /// The box of the coverage-ignore comments the change added, by file,
  /// or `null` when there is none. They fail nothing.
  ConsoleBox? newCoverageIgnores(GateDetails gate) {
    if (gate.newCoverageIgnores.isEmpty) return null;
    final byFile = <String, List<CoverageIgnore>>{};
    for (final added in sortedByKey(
      gate.newCoverageIgnores,
      (added) => added.file,
    )) {
      (byFile[added.file] ??= []).add(added.ignore);
    }
    return ConsoleBox(
      'New coverage-ignore comments',
      [
        ConsoleTable(
          const [TableColumn.right('Line'), TableColumn('Comment')],
          _byFile(
            byFile,
            (inFile) => [
              for (final ignore
                  in inFile..sort((a, b) => a.line.compareTo(b.line)))
                CellRow([
                  Span('${ignore.line}'),
                  Span('coverage:ignore-${ignore.kind.name}'),
                ]),
            ],
          ),
        ),
      ],
      right: _inFiles(gate.newCoverageIgnores.length, byFile.length),
    );
  }

  /// The rows of each file of [byFile], under its path, with an empty row
  /// between two files.
  List<TableRow> _byFile<T>(
    Map<String, List<T>> byFile,
    List<TableRow> Function(List<T> inFile) rowsOf,
  ) => [
    for (final (index, MapEntry(key: file, value: inFile))
        in byFile.entries.indexed) ...[
      if (index > 0) const GapRow(),
      TextRow([Span(file, paint: style.bold)]),
      ...rowsOf(inFile),
    ],
  ];

  /// [count] in [files] files, as `3 in 2 files`.
  static String _inFiles(int count, int files) =>
      '$count in ${ConsoleStyle.count(files, 'file')}';

  /// The box of the changes the change made to the configuration, or
  /// `null` when there is none: each key with its value before and after.
  ConsoleBox? configurationChanges(GateDetails gate) {
    if (gate.configurationChanges.isEmpty) return null;
    return ConsoleBox('Configuration changes', [
      ConsoleTable(
        const [TableColumn('Key'), TableColumn('Before'), TableColumn('After')],
        [
          for (final change in gate.configurationChanges)
            CellRow([
              Span(change.key),
              Span(configurationValueText(change.before)),
              Span(configurationValueText(change.after)),
            ]),
        ],
      ),
    ], right: '${gate.configurationChanges.length}');
  }

  /// What to do about [result], a judgement that fails, and the command
  /// that judges again once it is done, in one sentence; `null` for one
  /// that passes.
  static String? next(AssayResult result) => switch (nextOf(result)) {
    null => null,
    (:final what, :final command) => 'Next: $what, then run `$command` again.',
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
      ?violationsToFix(reasons),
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

  /// The violations that [reasons] say are to be fixed: the blocking ones,
  /// the advisory ones where the gate fails on them, or both; `null` where
  /// no violation fails the judgement.
  static String? violationsToFix(List<FailureReason> reasons) => switch ((
    reasons.contains(FailureReason.blockingViolation),
    reasons.contains(FailureReason.advisoryViolation),
  )) {
    (true, true) => 'the blocking and the advisory violations',
    (true, false) => 'the blocking violations',
    (false, true) => 'the advisory violations',
    (false, false) => null,
  };

  /// What the verdict of [result] says of the advisory violations where
  /// they fail it, as the project's `assay.gate.fail_on_advisory` asks;
  /// `null` where none does.
  static String? advisoryFails(AssayResult result) =>
      result.failedBecause.contains(FailureReason.advisoryViolation)
      ? 'The project sets `assay.gate.fail_on_advisory`: its advisory '
            'violations fail the gate as blocking ones do.'
      : null;

  /// [word], a word of a command, as a shell takes it as one word: in
  /// single quotes where it holds anything but the characters of a plain
  /// path or name.
  static String _asWord(String word) =>
      RegExp(r'^[A-Za-z0-9_./:@%+=,^~-]+$').hasMatch(word)
      ? word
      : "'${word.replaceAll("'", r"'\''")}'";

  /// What the run removed from the baseline, or `null` when it removed
  /// nothing: the run changed a file of the project. The project judgement
  /// of the gate says it in its box on the baseline.
  static String? removedFromBaseline(AssayResult result) {
    final baseline = result.baseline;
    if (baseline == null ||
        baseline.removedNow == 0 ||
        _isProjectJudgement(result)) {
      return null;
    }
    final entries = baseline.removedNow == 1
        ? '1 entry that no longer matches'
        : '${baseline.removedNow} entries that no longer match';
    return 'Removed $entries from ${baseline.file}.';
  }

  /// The line the project judgement of the gate closes with, or `null` for
  /// any other result.
  static String? closing(AssayResult result) =>
      _isProjectJudgement(result) ? projectJudgementClosing : null;

  static const _fieldColumns = [
    TableColumn(''),
    TableColumn('', flexible: true),
  ];

  CellRow _field(String label, String value) =>
      CellRow([Span(label, paint: style.dim), Span(value)]);
}

/// The table of [records], growth records of a baseline file: each with
/// its sequence number, its time and the number of entries added. The
/// columns of the number and of the time are headed [number] and [time]:
/// in a box of the growth records alone, `#` and `When` say enough.
ConsoleTable growthRecordTable(
  List<BaselineGrowthRecord> records, {
  String number = 'Growth record',
  String time = 'Time',
}) => ConsoleTable(
  [
    TableColumn.right(number),
    TableColumn(time),
    const TableColumn.right('Added'),
  ],
  [
    for (final record in records)
      CellRow([
        Span('${record.seq}'),
        Span(growthTimeText(record.at)),
        Span('${record.added}'),
      ]),
  ],
);
