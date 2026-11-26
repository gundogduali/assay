import 'dart:convert';

import 'package:assay_cli/src/reporters/html_coverage.dart';
import 'package:assay_cli/src/reporters/html_data.dart';
import 'package:assay_cli/src/reporters/html_script.dart';
import 'package:assay_cli/src/reporters/html_sections.dart';
import 'package:assay_cli/src/reporters/html_style.dart';
import 'package:assay_cli/src/reporters/html_tables.dart';
import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/reporters/reporter.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:crypto/crypto.dart';

/// The HTML reporter: the metric report as one page, for a person to open
/// from the file system and to pass on.
///
/// The page needs nothing beside itself: its style and its script are in
/// it, and it names no outside address, for a font, a script, a style, an
/// image or anything else. A policy in the page itself lets the browser run
/// only that one style sheet and that one script, by their hashes.
///
/// It holds, in this order: the head, with the package, assay's version,
/// when the report was written, the preset and the limits in effect; the
/// summary of each metric; the tables of the functions, the classes and
/// the files, each the worst first, with every value and a mark on each
/// value over its limit; the files that were not measured; and how each
/// metric is counted. Under a configuration error nothing was measured, and
/// the page says so in the place of the summary and the tables. The table
/// of the files has the code lines of each. Where `metrics` was given a
/// coverage report, the summary ends with the line coverage, and the table
/// of the files has a column of it; where the check `duplicated_code` is
/// on, the summary ends with the duplicated code, and the table of the
/// files has a column of the duplicated lines of each.
///
/// The values stand twice in the page, apart from each other: as the
/// markup of the tables, which a reader sees with scripts switched off as
/// well, and as data in a block of its own, which the script sorts and
/// filters the tables by (see [htmlData]). A change of the look changes the
/// markup and the style, and leaves the data as it is.
///
/// It writes the metric report only: a result without metrics is no input
/// of it.
final class HtmlReporter implements Reporter {
  /// Creates the reporter. [clock] gives the time the report says it was
  /// written at: the time of the machine unless given.
  HtmlReporter({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// The id of the block of data in the page.
  static const dataId = 'assay-data';

  @override
  String report(AssayResult result) {
    final metrics = result.metrics;
    if (metrics == null) {
      throw ArgumentError.value(
        result.command,
        'result',
        'The HTML reporter writes the metric report only',
      );
    }
    return [
      '<!DOCTYPE html>',
      '<html lang="en">',
      _documentHead(metrics),
      '<body>',
      '<main>',
      ..._body(result, metrics, _clock()),
      '</main>',
      '<script type="application/json" id="$dataId">'
          '${jsonInScript(htmlData(metrics))}</script>',
      '<script>$htmlScript</script>',
      '</body>',
      '</html>',
      '',
    ].join('\n');
  }

  static String _documentHead(MetricReport metrics) => [
    '<head>',
    '<meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width, initial-scale=1">',
    '<meta http-equiv="Content-Security-Policy" content="$contentPolicy">',
    '<meta name="color-scheme" content="light dark">',
    '<title>assay metric report'
        '${metrics.package == null ? '' : ': ${escaped(metrics.package ?? '')}'}'
        '</title>',
    '<style>$htmlStyle</style>',
    '</head>',
  ].join('\n');

  static List<String> _body(
    AssayResult result,
    MetricReport metrics,
    DateTime writtenAt,
  ) {
    final head = headSection(result, metrics, writtenAt);
    if (result.configuration.errors.isNotEmpty) {
      return [head, configurationErrorsSection(result), footSection()];
    }
    final withCoverage = metrics.coverage != null;
    final tables = [
      functionsTable(metrics),
      classesTable(metrics),
      filesTable(metrics),
    ];
    final notMeasured = notMeasuredSection(result);
    return [
      head,
      summarySection(metrics),
      _jumps(tables, notMeasured: result.filesNotJudged),
      _legendOf(withCoverage: withCoverage),
      for (final table in tables) table.markup,
      ?notMeasured,
      footSection(
        withCoverage: withCoverage,
        withDuplication: metrics.duplication != null,
      ),
    ];
  }

  static String _jumps(List<HtmlTable> tables, {required int notMeasured}) {
    String jump(String anchor, String title, int count) =>
        '<a href="#$anchor">$title <span>${grouped(count)}</span></a>';
    return [
      '<nav class="jump" aria-label="Tables">',
      for (final table in tables)
        jump(table.table, table.title, table.rows.length),
      if (notMeasured > 0) jump('not-measured', 'Not measured', notMeasured),
      '</nav>',
    ].join('\n');
  }

  /// The legend of the marks, with those of coverage [withCoverage].
  static String _legendOf({required bool withCoverage}) =>
      '<p class="legend">'
      '<span><span class="sample over">$_overSample</span> over its limit'
      '</span>'
      '<span><span class="sample quiet">$_quietSample</span> over its '
      'limit, silenced by a suppression</span>'
      '<span><span class="sample quiet">$_takenOverSample</span> over its '
      'limit, taken over by the violation of another limit rule at the '
      'function</span>'
      '<span><span class="tag">no limit here</span> the limit rule '
      'excludes the file</span>'
      '${withCoverage ? coverageLegend : ''}'
      '</p>';

  static const _overSample = '&#9650; 72 / 60';

  static const _quietSample =
      '&#9651; 72 / 60<span class="tag">suppressed</span>';

  static const _takenOverSample =
      '&#9651; 72 / 60<span class="tag">taken over</span>';

  /// The policy of the page: nothing may be loaded, and only the page's own
  /// style sheet and script may apply, each named by its hash.
  static final String contentPolicy = [
    "default-src 'none'",
    "style-src '${_hashOf(htmlStyle)}'",
    "script-src '${_hashOf(htmlScript)}'",
    "base-uri 'none'",
    "form-action 'none'",
  ].join('; ');

  static String _hashOf(String text) =>
      'sha256-${base64.encode(sha256.convert(utf8.encode(text)).bytes)}';
}
