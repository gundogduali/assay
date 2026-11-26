import 'dart:convert';

import 'package:assay_cli/src/reporters/console_conditions.dart';
import 'package:assay_cli/src/reporters/console_coverage.dart';
import 'package:assay_cli/src/reporters/gate_text.dart';
import 'package:assay_cli/src/reporters/markdown_comparison.dart';
import 'package:assay_cli/src/reporters/markdown_text.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/gate_details.dart';

/// The blocks of the Markdown report that only a result of the gate has:
/// the gate conditions with the line coverage, how the project moved since
/// the snapshots the run was compared with, the entries the change added
/// to the baseline, the suppressions and the coverage-ignore comments it
/// added, the changes it made to the configuration, and what the person is
/// told of the run besides.
///
/// Each list shows its first ten, and says how many there are in all.
final class MarkdownGate {
  /// Creates the blocks of [gate].
  const MarkdownGate(this.gate);

  /// The gate's part of the result the blocks are of.
  final GateDetails gate;

  /// The blocks, none that would be empty: the gate conditions first, as
  /// they may fail the gate, and the comparison with the snapshots after
  /// them, then what the change added and changed in the order of the
  /// console report, and the notes last.
  List<String> get blocks => [
    ?conditions(),
    ?MarkdownComparison(gate.comparison).block,
    ?markdownList(
      'Entries added to the baseline',
      gate.baselineGrowth,
      heading: const ['File', 'Rule', 'Growth record'],
      cellsOf: (entry) => [
        markdownText(entry.file),
        markdownText(entry.rule),
        '${entry.addedIn ?? '-'}',
      ],
    ),
    ..._whatTheChangeAdded(),
    ?markdownList(
      'Configuration changes',
      gate.configurationChanges,
      heading: const ['Key', 'Before', 'After'],
      cellsOf: (change) => [
        markdownText(change.key),
        markdownText(_valueOf(change.before)),
        markdownText(_valueOf(change.after)),
      ],
    ),
    ?_notes(),
  ];

  /// The blocks of the suppressions and of the coverage-ignore comments
  /// the change added, each by file and line, none that would be empty.
  List<String> _whatTheChangeAdded() => [
    ?markdownList(
      'New suppressions',
      _inOrder(
        gate.newSuppressions,
        (added) => (added.file, added.suppression.line),
      ),
      heading: const ['File', 'Suppression'],
      cellsOf: (added) => [
        markdownText(added.file),
        markdownText(suppressionText(added.suppression)),
      ],
    ),
    ?markdownList(
      'New coverage-ignore comments',
      _inOrder(
        gate.newCoverageIgnores,
        (added) => (added.file, added.ignore.line),
      ),
      heading: const ['File', 'Comment'],
      cellsOf: (added) => [
        markdownText(added.file),
        markdownText(coverageIgnoreText(added.ignore)),
      ],
    ),
  ];

  /// The block of the gate conditions, or `null` where there is no
  /// condition, the gate was given no coverage report and measured no
  /// duplicated code: a row for each condition with what it measured, its
  /// threshold and its status, why it was not judged where it was not, the
  /// line coverage by the report and the duplicated code.
  String? conditions() {
    final coverage = gate.coverage;
    final duplication = gate.duplication;
    if (gate.conditions.isEmpty && coverage == null && duplication == null) {
      return null;
    }
    return [
      '### Gate conditions',
      '',
      if (gate.conditions.isEmpty)
        'No condition is written under `assay.gate`.'
      else
        markdownTable(
          const ['Condition', 'Measured', 'Threshold', 'Status'],
          [for (final condition in gate.conditions) _rowOf(condition)],
          alignedRight: const {1, 2},
        ),
      if (coverage != null) ...[
        '',
        'Line coverage: '
            '${markdownText(ConditionsBlock.coverageLine(coverage))}.',
      ],
      if (duplication != null) ...[
        '',
        'Duplication: '
            '${markdownText(ConditionsBlock.duplicationLine(duplication))}.',
      ],
    ].join('\n');
  }

  static List<String> _rowOf(ConditionOutcome condition) => [
    markdownText(ConditionsBlock.nameOf(condition)),
    switch (condition.value) {
      final value? => CoverageBlock.percentText(
        value,
        decimals: condition.decimals,
      ),
      null => '-',
    },
    'at ${condition.bound.key} ${condition.threshold}%',
    markdownText(switch (condition.status) {
      ConditionStatus.passed => 'passed',
      ConditionStatus.failed => 'failed',
      ConditionStatus.notJudged => 'not judged: ${condition.why ?? ''}',
    }),
  ];

  /// The block of what the person is told of the run besides its result,
  /// with the note that no snapshot was found to compare with, or `null`
  /// where it says nothing.
  String? _notes() {
    final notes = [
      for (final note in gate.run.notes) markdownLine(note),
      ?MarkdownComparison(gate.comparison).note,
    ];
    if (notes.isEmpty) return null;
    return ['### Notes', '', for (final note in notes) '- $note'].join('\n');
  }

  /// [items] in the order of their places, which [placeOf] gives: by the
  /// path of the file, and by the line in a file.
  static List<T> _inOrder<T>(
    List<T> items,
    (String, int) Function(T item) placeOf,
  ) => items.toList()
    ..sort((a, b) {
      final (fileOfA, lineOfA) = placeOf(a);
      final (fileOfB, lineOfB) = placeOf(b);
      final byFile = fileOfA.compareTo(fileOfB);
      return byFile != 0 ? byFile : lineOfA.compareTo(lineOfB);
    });

  /// A value of a configuration change as JSON writes it, or `(not set)`
  /// where the entry was not there.
  static String _valueOf(Object? value) =>
      value == null ? '(not set)' : jsonEncode(value);
}
