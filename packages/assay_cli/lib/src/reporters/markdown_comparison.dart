import 'package:assay_cli/src/reporters/markdown_text.dart';
import 'package:assay_cli/src/snapshot/snapshot_comparison.dart';
import 'package:assay_cli/src/trend/trend.dart';

/// What the Markdown report of a run of the gate says of the snapshots
/// that `--compare-with` named: the block of how the project moved since
/// their latest point, or the note that none was found.
///
/// The block is headed by the point compared with, by its branch, its
/// commit and its day, as `Since main (3f1c2ab, 2026-11-20)`: on a change
/// since a commit, the point of that commit, and where the snapshots hold
/// none, their latest point, which the heading says is not of the change's
/// base. A table gives
/// each measure that both the point and the run hold, its value then and
/// now and how it moved, in the numbers and the words of the trend, and a
/// list each event the trend finds between the two.
final class MarkdownComparison {
  /// Creates what the report says of [comparison], the comparison of the
  /// run, or `null` where it was compared with no snapshot.
  const MarkdownComparison(this.comparison);

  /// What the run says of the snapshots it was compared with.
  final GateComparison? comparison;

  /// What stands between what was and what is in the sentence of an event.
  static const _arrow = '→';

  /// The columns of the table that hold numbers, set to the right: the
  /// value then, the value now and the change.
  static const _numberColumns = {1, 2, 3};

  /// The block of the comparison, or `null` where the run was compared with
  /// no snapshot or no snapshot was found.
  String? get block => switch (comparison) {
    final SnapshotComparison compared => _blockOf(compared),
    NoEarlierSnapshot() || null => null,
  };

  /// The line among the notes where no snapshot was found where
  /// `--compare-with` named, or `null` where none is to be noted.
  String? get note => switch (comparison) {
    final NoEarlierSnapshot none => none.text(
      code: markdownCode,
      sentence: markdownText,
    ),
    SnapshotComparison() || null => null,
  };

  static String _blockOf(SnapshotComparison compared) => [
    '### Since ${_pointText(compared.then)}'
        '${compared.notOfTheBase ? ", the latest snapshot, not of this change's base" : ''}',
    '',
    if (compared.measures.isEmpty)
      'The snapshot and this run hold no measure in common.'
    else
      markdownTable(
        const ['Measure', 'Then', 'Now', 'Change'],
        [
          for (final measure in compared.measures)
            [
              measure.series.label,
              measure.then.text,
              measure.now.text,
              measure.change,
            ],
        ],
        alignedRight: _numberColumns,
      ),
    if (compared.events.isNotEmpty) ...[
      '',
      for (final event in compared.events)
        '- ${markdownLine(event.sentence(arrow: _arrow))}',
    ],
  ].join('\n');

  /// How the heading names [point]: by its branch, with its commit and its
  /// day; by its commit and its day where it was taken on no branch; and by
  /// its day where it was taken at no commit.
  static String _pointText(TrendPoint point) =>
      switch ((point.commit?.branch, point.shortCommit)) {
        (final branch?, final commit?) =>
          '${markdownText(branch)} (${markdownText(commit)}, ${point.day})',
        (null, final commit?) => '${markdownText(commit)} (${point.day})',
        (_, null) => 'the snapshot of ${point.day}',
      };
}
