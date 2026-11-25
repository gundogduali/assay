/// The line coverage in the HTML metric report, where `metrics` was given a
/// coverage report: a card after those of the metrics, a column of the
/// table of the files, entries of the legend and a line of the foot. A
/// report without coverage has none of them.
library;

import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/result/metric_report.dart';

/// The coverage of each file of [report] by its path, or `null` when no
/// coverage report was given.
Map<String, FileCoverage>? coverageByPath(MetricReport report) =>
    switch (report.coverage) {
      final coverage? => {for (final file in coverage.files) file.path: file},
      null => null,
    };

/// The card of [coverage] in the summary: the share of the coverable lines
/// that ran, the lines, the report, the files measured, and what the
/// figure leaves aside.
String coverageCard(ProjectCoverage coverage) {
  final total = coverage.total;
  final files = coverage.files;
  final stale = files.where((file) => file.stale).length;
  final ignored = files.fold(0, (sum, file) => sum + file.ignored.length);
  return [
    '<article class="card">',
    '<div class="title"><h3>Line coverage</h3></div>',
    _top(total),
    '<p class="where">by the report<span class="path">'
        '${breakable(coverage.report)}</span></p>',
    '<dl>',
    '<div><dt>Measured</dt><dd>${grouped(files.length)} '
        '${files.length == 1 ? 'file' : 'files'}</dd></div>',
    '<div><dt>Not in the report</dt>'
        '<dd>${grouped(coverage.notInReport)}</dd></div>',
    '<div><dt>Stale</dt><dd>${grouped(stale)}</dd></div>',
    '<div><dt>Ignored lines</dt><dd>${grouped(ignored)}</dd></div>',
    '</dl>',
    ?_notMeasured(coverage),
    '</article>',
  ].join('\n');
}

/// The share of [total] in large, with its lines beside it.
String _top(CoverageCount total) {
  final (value, label) = switch (total.percent) {
    final percent? => (
      percentText(percent),
      '${grouped(total.covered)} of ${grouped(total.coverable)} lines ran',
    ),
    null => ('&#8211;', 'no coverable line'),
  };
  return '<div class="top"><span class="value">$value</span>'
      '<span class="label">$label</span></div>';
}

/// The line on the files the report lists that are not measured, those
/// that are no longer there among them, or none.
String? _notMeasured(ProjectCoverage coverage) {
  final parts = [
    if (coverage.leftOut > 0)
      '${grouped(coverage.leftOut)} '
          '${coverage.leftOut == 1 ? 'file' : 'files'} of the project',
    if (coverage.outsideProject > 0)
      '${grouped(coverage.outsideProject)} outside it',
    if (coverage.gone.isNotEmpty)
      '${grouped(coverage.gone.length)} no longer there',
  ];
  if (parts.isEmpty) return null;
  return '<p class="excluded">Listed in the report and not measured: '
      '${parts.join(', ')}</p>';
}

/// The cell of [file] in the column of the coverage of the files table:
/// its share, marked where the report does not list it and where it is
/// stale; a dash for a file that has no coverable line, and nothing for
/// one whose coverage is not measured, [file] `null`, such as a test.
String coverageCell(FileCoverage? file) {
  if (file == null) return '<td class="n"></td>';
  final count = file.count;
  final percent = count.percent;
  if (percent == null) return '<td class="n">&#8211;</td>';
  final tags = [
    if (!file.inReport) '<span class="tag">not in the report</span>',
    if (file.stale) '<span class="tag">stale</span>',
  ].join();
  return '<td class="n" title="${grouped(count.covered)} of '
      '${grouped(count.coverable)} coverable lines ran">'
      '${percentText(percent)}$tags</td>';
}

/// [percent], a share in percent, as the report writes it: to one decimal,
/// as `72.4%`.
String percentText(double percent) => '${percent.toStringAsFixed(1)}%';

/// The entries of the legend on the marks of coverage.
const coverageLegend =
    '<span><span class="tag">not in the report</span> no test loaded the '
    'file</span>'
    '<span><span class="tag">stale</span> the file changed after the report '
    'was written</span>';

/// How the foot of the report says line coverage is counted.
const coverageCounted =
    '<div><dt>Line coverage</dt><dd>Per file under <code>lib/</code>: the '
    'share of its coverable lines that ran, by the coverage report its tests '
    'wrote. A file the report does not list counts as not run, with the '
    'coverable lines assay counts itself. The lines that coverage-ignore '
    'comments take out count in no file. What the report says of a stale '
    'file is not what the file holds now.</dd></div>';
