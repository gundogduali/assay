import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_coverage.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';

/// The box of the duplicated code in the console form of the metric
/// report, where the check `duplicated_code` is on: titled with the share
/// of the code lines that are duplicated and the number of files on the
/// right, a row with the counts and the regions, a row with the blocks and
/// the thresholds they were found by, and a table of the files with most
/// duplicated lines.
///
/// Of the files that have a duplicated line, the [shown] with most are
/// listed, the most first and of as many in the order of their paths, each
/// with its share, its duplicated and code lines and its path; a last row
/// counts the files left out, which the JSON form lists.
///
/// A share is rounded up to one decimal, so that a file with one
/// duplicated line never shows 0.0%.
final class DuplicationBlock {
  /// Creates the box of [duplication], drawn in [style].
  const DuplicationBlock(this.style, this.duplication);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The duplication the box is of.
  final ReportedDuplication duplication;

  /// How many files are listed at most.
  static const shown = 10;

  /// The box.
  ConsoleBox box() {
    final files = mostFirst(duplication.files);
    final listed = files.take(shown).toList();
    final left = files.length - listed.length;
    final settings = duplication.settings;
    return ConsoleBox(
      'Duplication',
      [
        BoxText.of(_counts()),
        BoxText.of(
          '${ConsoleStyle.count(duplication.blocks, 'block')} of at least '
          '${settings.minTokens} tokens and ${settings.minLines} lines, '
          'sought across lib/',
          paint: style.dim,
        ),
        if (listed.isNotEmpty) ...[const BoxGap(), _table(listed, left)],
      ],
      right: style.joined([
        switch (duplication.total.percent) {
          final percent? => percentText(percent),
          null => 'no code line',
        },
        ConsoleStyle.count(duplication.files.length, 'file'),
      ]),
    );
  }

  /// The table of [listed], the files with most duplicated lines, and a
  /// row that counts the [left] that are not listed, where there are any.
  ConsoleTable _table(
    List<MapEntry<String, DuplicationCount>> listed,
    int left,
  ) => ConsoleTable(
    const [
      TableColumn.right('Duplicated'),
      TableColumn.right('Lines'),
      TableColumn('File'),
    ],
    [
      for (final MapEntry(key: path, value: count) in listed)
        CellRow([
          Span(percentText(count.percent ?? 0)),
          Span('${count.duplicatedLines}/${count.codeLines}'),
          Span(path),
        ]),
      if (left > 0) CoverageBlock.moreFilesRow(style, left),
    ],
  );

  String _counts() {
    if (duplication.files.isEmpty) return 'No file under lib/ was measured';
    final total = duplication.total;
    return '${total.duplicatedLines} of ${total.codeLines} code lines are '
        'duplicated, in ${ConsoleStyle.count(duplication.regions, 'region')}';
  }

  /// The counts of the files of [files] that have a duplicated line, by
  /// their paths, the most duplicated lines first, and of as many in the
  /// order of the paths.
  static List<MapEntry<String, DuplicationCount>> mostFirst(
    Map<String, FileDuplication> files,
  ) => [
    for (final MapEntry(key: path, value: file) in files.entries)
      if (file.duplicatedLines.isNotEmpty) MapEntry(path, file.count),
  ]..sort(_byLines);

  static int _byLines(
    MapEntry<String, DuplicationCount> one,
    MapEntry<String, DuplicationCount> other,
  ) {
    final byLines = other.value.duplicatedLines.compareTo(
      one.value.duplicatedLines,
    );
    return byLines != 0 ? byLines : one.key.compareTo(other.key);
  }

  /// [percent], a share in percent, as the console writes it: to one
  /// decimal, as `4.2%`.
  static String percentText(double percent) => '${percent.toStringAsFixed(1)}%';
}
