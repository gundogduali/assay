import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/console_table.dart';

/// The box of the line coverage in the console form of the metric report,
/// where `metrics` was given a coverage report: titled with the share of
/// the coverable lines that ran and the number of files measured on the
/// right, a row with the counts and the report, what the figure leaves
/// aside, and a table of the files with the lowest share.
///
/// What it leaves aside is said on a row of its own where there is any:
/// the files measured that the report does not list, which count as not
/// run, the stale ones, and the lines coverage-ignore comments take out;
/// and on another the files the report lists that are not measured, those
/// that are no longer there among them. Of the files that have a coverable
/// line, the [shown] with the lowest share are listed, the lowest first,
/// each with its share, its covered and coverable lines and its path,
/// marked where the report does not list it and where it is stale; a last
/// row counts the files left out, which the JSON form lists.
final class CoverageBlock {
  /// Creates the box of [coverage], drawn in [style].
  const CoverageBlock(this.style, this.coverage);

  /// The marks and the colour the text is drawn with.
  final ConsoleStyle style;

  /// The coverage the box is of.
  final ProjectCoverage coverage;

  /// How many files are listed at most.
  static const shown = 10;

  /// The box.
  ConsoleBox box() {
    final files = lowestFirst(coverage.files);
    final listed = files.take(shown).toList();
    final left = files.length - listed.length;
    return ConsoleBox(
      'Line coverage',
      [
        BoxText.of(_counts()),
        ..._aside(),
        if (listed.isNotEmpty) ...[const BoxGap(), _table(listed, left)],
      ],
      right: style.joined([
        switch (coverage.total.percent) {
          final percent? => percentText(percent),
          null => 'no coverable line',
        },
        ConsoleStyle.count(coverage.files.length, 'file'),
      ]),
    );
  }

  /// The table of [listed], the files with the lowest share, and a row
  /// that counts the [left] that are not listed, where there are any.
  ConsoleTable _table(List<FileCoverage> listed, int left) => ConsoleTable(
    const [
      TableColumn.right('Coverage'),
      TableColumn.right('Lines'),
      TableColumn('File'),
      TableColumn(''),
    ],
    [
      for (final file in listed) _rowOf(file),
      if (left > 0) moreFilesRow(style, left),
    ],
  );

  String _counts() {
    if (coverage.files.isEmpty) {
      return 'No file under lib/ was measured, by the report '
          '${coverage.report}';
    }
    final total = coverage.total;
    return '${total.covered} of ${total.coverable} coverable lines ran, by '
        'the report ${coverage.report}';
  }

  /// The rows on what the figure leaves aside, or none.
  List<BoxText> _aside() {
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
        BoxText.of(style.joined(measured), paint: style.dim),
      if (notMeasured.isNotEmpty)
        BoxText.of(
          'Listed in the report and not measured: ${notMeasured.join(', ')}',
          paint: style.dim,
        ),
    ];
  }

  /// The row of [file]: its share, its covered and coverable lines, its
  /// path, and whether the report lists it and whether it is stale.
  CellRow _rowOf(FileCoverage file) => CellRow([
    Span(percentText(file.count.percent ?? 0)),
    Span('${file.covered.length}/${file.coverable.length}'),
    Span(file.path),
    Span(
      style.joined([
        if (!file.inReport) 'not in the report',
        if (file.stale) 'stale',
      ]),
      paint: style.dim,
    ),
  ]);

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

  /// The row that counts the [left] files a table of the metric report
  /// does not list, which the JSON form lists.
  static TextRow moreFilesRow(ConsoleStyle style, int left) => TextRow([
    Span(
      '${ConsoleStyle.count(left, 'more file')}, listed by '
      '`assay metrics --reporter json`',
      paint: style.dim,
    ),
  ]);

  /// [percent], a share in percent, as the console writes it: to one
  /// decimal, as `72.4%`, or to [decimals] decimals, as the share of a
  /// gate condition is beside a threshold that has more.
  static String percentText(double percent, {int decimals = 1}) =>
      '${percent.toStringAsFixed(decimals)}%';
}
