import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/reporters/console_style.dart';

/// The block of the line coverage in the console form of the metric
/// report, where `metrics` was given a coverage report: a heading with the
/// share of the coverable lines that ran and the number of files measured,
/// a line with the counts and the report, what the figure leaves aside, and
/// the files with the lowest share.
///
/// What it leaves aside is said on a line of its own where there is any:
/// the files measured that the report does not list, which count as not
/// run, the stale ones, and the lines coverage-ignore comments take out;
/// and on another the files the report lists that are not measured, those
/// that are no longer there among them. Of the
/// files that have a coverable line, the [shown] with the lowest share are
/// listed, the lowest first, each with its share, its covered and coverable
/// lines and its path, marked where the report does not list it and where
/// it is stale; a last line counts the files left out, which the JSON form
/// lists.
final class CoverageBlock {
  /// Creates the block of [coverage], drawn in [style].
  const CoverageBlock(this.style, this.coverage);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The coverage the block is of.
  final ProjectCoverage coverage;

  /// How many files are listed at most.
  static const shown = 10;

  /// The column in which the chip of the heading stands.
  static const _chipColumn = 41;

  /// The block.
  String block() {
    final files = lowestFirst(coverage.files);
    final listed = files.take(shown).toList();
    final left = files.length - listed.length;
    return [
      _heading(),
      ...style.wrapped(_counts(), first: '  '),
      ..._asideLines(),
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
      switch (coverage.total.percent) {
        final percent? => percentText(percent),
        null => 'no coverable line',
      },
      ConsoleStyle.count(coverage.files.length, 'file'),
    ]);
    return style.heading(
      'Line coverage',
      style.chip(chip),
      column: _chipColumn,
    );
  }

  String _counts() {
    final report = ConsoleStyle.shown(coverage.report);
    if (coverage.files.isEmpty) {
      return 'No file under lib/ was measured, by the report $report';
    }
    final total = coverage.total;
    return '${total.covered} of ${total.coverable} coverable lines ran, by '
        'the report $report';
  }

  /// The lines on what the figure leaves aside, or none.
  List<String> _asideLines() {
    final files = coverage.files;
    final stale = files.where((file) => file.stale).length;
    final ignored = files.fold(0, (sum, file) => sum + file.ignored.length);
    final measured = [
      if (coverage.notInReport > 0)
        '${ConsoleStyle.count(coverage.notInReport, 'file')} not in the '
            'report, counted as not run',
      if (stale > 0) '$stale stale',
      if (ignored > 0) '${ConsoleStyle.count(ignored, 'line')} ignored',
    ];
    final notMeasured = [
      if (coverage.leftOut > 0)
        '${ConsoleStyle.count(coverage.leftOut, 'file')} of the project',
      if (coverage.outsideProject > 0) '${coverage.outsideProject} outside it',
      if (coverage.gone.isNotEmpty) '${coverage.gone.length} no longer there',
    ];
    return [
      if (measured.isNotEmpty)
        ...style.wrapped(style.joined(measured), first: '  ', paint: style.dim),
      if (notMeasured.isNotEmpty)
        ...style.wrapped(
          'Listed in the report and not measured: ${notMeasured.join(', ')}',
          first: '  ',
          paint: style.dim,
        ),
    ];
  }

  /// The rows of [files], their shares, counts and paths set in columns.
  List<String> _rowsOf(List<FileCoverage> files) {
    String widest(Iterable<String> texts) =>
        texts.fold('', (wide, text) => text.length > wide.length ? text : wide);
    final percents = [
      for (final file in files) percentText(file.count.percent ?? 0),
    ];
    final percentWidth = widest(percents).length;
    final coveredWidth = widest(files.map((f) => '${f.covered.length}')).length;
    final coverableWidth = widest(
      files.map((f) => '${f.coverable.length}'),
    ).length;
    return [
      for (final (index, file) in files.indexed)
        ..._rowOf(
          file,
          start:
              '    ${percents[index].padLeft(percentWidth)}  '
              '${'${file.covered.length}'.padLeft(coveredWidth)}/'
              '${'${file.coverable.length}'.padRight(coverableWidth)}  ',
        ),
    ];
  }

  /// The row of [file] after [start], its share and counts: its path and
  /// its marks, which go on the line below where they do not fit beside it.
  List<String> _rowOf(FileCoverage file, {required String start}) {
    final path = ConsoleStyle.shown(file.path);
    final marks = [
      if (!file.inReport) style.chip('not in the report'),
      if (file.stale) style.chip('stale'),
    ].join('  ');
    final oneLine = '$start$path  $marks'.trimRight();
    if (marks.isEmpty ||
        ConsoleStyle.columnsOf(oneLine) <= ConsoleStyle.lineWidth) {
      return [oneLine];
    }
    return ['$start$path', '${' ' * ConsoleStyle.columnsOf(start)}$marks'];
  }

  /// The files of [files] that have a coverable line, the lowest share
  /// first; of two equal shares the one with more lines that did not run,
  /// and else in the order of the paths. Shares are compared by their
  /// counts, not by the rounded percent.
  static List<FileCoverage> lowestFirst(List<FileCoverage> files) => [
    for (final file in files)
      if (file.coverable.isNotEmpty) file,
  ]..sort(_byShare);

  static int _byShare(FileCoverage one, FileCoverage other) {
    final a = one.count;
    final b = other.count;
    final byShare = (a.covered * b.coverable).compareTo(
      b.covered * a.coverable,
    );
    if (byShare != 0) return byShare;
    final byLeft = (b.coverable - b.covered).compareTo(a.coverable - a.covered);
    return byLeft != 0 ? byLeft : one.path.compareTo(other.path);
  }

  /// [percent], a share in percent, as the console writes it: to one
  /// decimal, as `72.4%`, or to [decimals] decimals, as the share of a
  /// gate condition is beside a threshold that has more.
  static String percentText(double percent, {int decimals = 1}) =>
      '${percent.toStringAsFixed(decimals)}%';
}
