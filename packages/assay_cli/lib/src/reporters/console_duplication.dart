import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:assay_cli/src/reporters/console_style.dart';

/// The block of the duplicated code in the console form of the metric
/// report, where the check `duplicated_code` is on: a heading with the
/// share of the code lines that are duplicated and the number of files, a
/// line with the counts and the regions, a line with the blocks and the
/// thresholds they were found by, and the files with most duplicated lines.
///
/// Of the files that have a duplicated line, the [shown] with most are
/// listed, the most first and of as many in the order of their paths, each
/// with its share, its duplicated and code lines and its path; a last line
/// counts the files left out, which the JSON form lists.
///
/// A share is rounded up to one decimal, so that a file with one
/// duplicated line never shows 0.0%.
final class DuplicationBlock {
  /// Creates the block of [duplication], drawn in [style].
  const DuplicationBlock(this.style, this.duplication);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The duplication the block is of.
  final ReportedDuplication duplication;

  /// How many files are listed at most.
  static const shown = 10;

  /// The column in which the chip of the heading stands.
  static const _chipColumn = 41;

  /// The block.
  String block() {
    final files = mostFirst(duplication.files);
    final listed = files.take(shown).toList();
    final left = files.length - listed.length;
    final settings = duplication.settings;
    return [
      _heading(),
      ...style.wrapped(_counts(), first: '  '),
      ...style.wrapped(
        '${ConsoleStyle.count(duplication.blocks, 'block')} of at least '
        '${settings.minTokens} tokens and ${settings.minLines} lines, sought '
        'across lib/',
        first: '  ',
        paint: style.dim,
      ),
      ..._rowsOf(listed),
      if (left > 0)
        style.dim(
          '  ${ConsoleStyle.count(left, 'more file')}, listed by '
          '`assay metrics --reporter json`',
        ),
    ].join('\n');
  }

  String _heading() {
    final chip = style.joined([
      switch (duplication.total.percent) {
        final percent? => percentText(percent),
        null => 'no code line',
      },
      ConsoleStyle.count(duplication.files.length, 'file'),
    ]);
    return style.heading('Duplication', style.chip(chip), column: _chipColumn);
  }

  String _counts() {
    if (duplication.files.isEmpty) return 'No file under lib/ was measured';
    final total = duplication.total;
    return '${total.duplicatedLines} of ${total.codeLines} code lines are '
        'duplicated, in ${ConsoleStyle.count(duplication.regions, 'region')}';
  }

  /// The rows of [files], their shares, counts and paths set in columns.
  List<String> _rowsOf(List<MapEntry<String, DuplicationCount>> files) {
    String widest(Iterable<String> texts) =>
        texts.fold('', (wide, text) => text.length > wide.length ? text : wide);
    final percents = [
      for (final file in files) percentText(file.value.percent ?? 0),
    ];
    final percentWidth = widest(percents).length;
    final duplicatedWidth = widest(
      files.map((file) => '${file.value.duplicatedLines}'),
    ).length;
    final codeWidth = widest(
      files.map((file) => '${file.value.codeLines}'),
    ).length;
    return [
      for (final (index, MapEntry(key: path, value: count)) in files.indexed)
        '    ${percents[index].padLeft(percentWidth)}  '
            '${'${count.duplicatedLines}'.padLeft(duplicatedWidth)}/'
            '${'${count.codeLines}'.padRight(codeWidth)}  '
            '${ConsoleStyle.shown(path)}',
    ];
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
