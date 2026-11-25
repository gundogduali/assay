/// The code lines and the duplicated code in the HTML metric report.
///
/// Every file has its code lines, in a column of the table of the files
/// and in how the foot says they are counted. Where the check
/// `duplicated_code` is on, the duplicated code adds a card after those of
/// the metrics and of the coverage, a column of the table of the files and
/// a line of the foot. A report without it has none of these.
library;

import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:assay_cli/src/reporters/html_coverage.dart';
import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/result/metric_report.dart';

/// The duplication of each file of [report] by its path, or `null` where
/// `duplicated_code` is switched off.
Map<String, FileDuplication>? duplicationByPath(MetricReport report) =>
    report.duplication?.files;

/// The card of [duplication] in the summary: the share of the code lines
/// that are duplicated, the lines, the files measured, the regions, the
/// blocks and the thresholds they were found by.
String duplicationCard(ReportedDuplication duplication) {
  final total = duplication.total;
  final files = duplication.files.length;
  final settings = duplication.settings;
  final (value, label) = switch (total.percent) {
    final percent? => (
      percentText(percent),
      '${grouped(total.duplicatedLines)} of ${grouped(total.codeLines)} code '
          'lines duplicated',
    ),
    null => ('&#8211;', 'no code line'),
  };
  return [
    '<article class="card">',
    '<div class="title"><h3>Duplication</h3></div>',
    '<div class="top"><span class="value">$value</span>'
        '<span class="label">$label</span></div>',
    '<dl>',
    '<div><dt>Measured</dt><dd>${grouped(files)} '
        '${files == 1 ? 'file' : 'files'}</dd></div>',
    '<div><dt>Regions</dt><dd>${grouped(duplication.regions)}</dd></div>',
    '<div><dt>Blocks</dt><dd>${grouped(duplication.blocks)}</dd></div>',
    '<div><dt>Smallest block</dt><dd>${grouped(settings.minTokens)} tokens, '
        '${grouped(settings.minLines)} lines</dd></div>',
    '</dl>',
    '</article>',
  ].join('\n');
}

/// The cell of [file] in the column of the duplicated lines of the files
/// table: their number, with the share of the code lines they are; nothing
/// for a file the detection does not read, [file] `null`, such as a test.
String duplicationCell(FileDuplication? file) {
  if (file == null) return '<td class="n"></td>';
  final count = file.count;
  final share = switch (count.percent) {
    final percent? => ' (${percentText(percent)})',
    null => '',
  };
  return '<td class="n" title="${grouped(count.duplicatedLines)} of '
      '${grouped(count.codeLines)} code lines duplicated$share">'
      '${grouped(count.duplicatedLines)}</td>';
}

/// How the foot of the report says code lines are counted.
const codeLinesCounted =
    '<div><dt>Code lines</dt><dd>Per file: the lines a token of its code '
    'lies on, each line of a string that spans several and the directives '
    'counting. Blank lines and lines that hold only a comment are not '
    'counted. No rule limits them.</dd></div>';

/// How the foot of the report says duplicated code is counted.
const duplicationCounted =
    '<div><dt>Duplication <code>duplicated_code</code></dt><dd>Per file '
    'under <code>lib/</code> that is not generated: its code lines that lie '
    'in a region copied elsewhere, a copy being a run of tokens that names, '
    'keywords and punctuation make the same, whatever its texts and numbers, '
    'its comments and its layout. Copies are sought across every such file, '
    'those not measured among them. The share is rounded up.</dd></div>';
