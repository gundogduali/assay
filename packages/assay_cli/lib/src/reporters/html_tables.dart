import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/reporters/html_cells.dart';
import 'package:assay_cli/src/reporters/html_coverage.dart';
import 'package:assay_cli/src/reporters/html_data.dart';
import 'package:assay_cli/src/reporters/html_duplication.dart';
import 'package:assay_cli/src/reporters/html_text.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// One column of a table of the HTML metric report: its heading, the key
/// its values are sorted by, whether they are numbers, and a line below the
/// heading such as the limit.
typedef HtmlColumn = ({String heading, String key, bool numeric, String? note});

/// A table of the HTML metric report in its section: a heading with the
/// number of rows, the field to filter with, and the rows in the order the
/// table opens in.
///
/// Each row carries the index of its function, class or file in the data
/// of the page, the order of the files and, within a file, the order of the
/// source, so that the script can sort the rows by the values there.
final class HtmlTable {
  /// Creates the table [table] under the heading [title].
  const HtmlTable({
    required this.table,
    required this.title,
    required this.columns,
    required this.rows,
  });

  /// The name of the table, the key of its rows in the data and the anchor
  /// of its section.
  final String table;

  /// The heading of the section.
  final String title;

  /// The columns, in order.
  final List<HtmlColumn> columns;

  /// The rows, each a `<tr>` element, the worst first.
  final List<String> rows;

  /// The section that holds the table.
  String get markup => [
    '<section class="table" id="$table" aria-labelledby="$table-title">',
    '<div class="bar">',
    '<h2 id="$table-title">$title</h2>',
    '<div class="tools">',
    '<input type="search" placeholder="Filter by path or name" hidden '
        'aria-label="Filter the ${title.toLowerCase()} by path or name">',
    '<output><span class="state">Worst first</span>'
        '<span class="shown"></span></output>',
    '</div>',
    '</div>',
    if (rows.isEmpty)
      '<p class="empty">Nothing was measured.</p>'
    else ...[
      '<div class="box" tabindex="0" role="region" '
          'aria-label="${escaped(title)}">',
      '<table data-table="$table">',
      '<thead><tr>${columns.map(_heading).join()}</tr></thead>',
      '<tbody>',
      ...rows,
      '</tbody>',
      '</table>',
      '</div>',
    ],
    '</section>',
  ].join('\n');

  static String _heading(HtmlColumn column) {
    final numeric = column.numeric ? ' class="n"' : '';
    final note = switch (column.note) {
      final note? => '<small>${escaped(note)}</small>',
      null => '',
    };
    return '<th scope="col"$numeric data-key="${column.key}" '
        'data-type="${column.numeric ? 'num' : 'text'}" '
        'data-label="${column.heading.toLowerCase()}">'
        '${column.heading}$note</th>';
  }
}

/// A function or a class of the report, with its index in the data and the
/// file it is declared in.
typedef _Entry = ({int index, FileMetrics file, MeasuredDeclaration item});

/// The table of the functions of [report], the most values over their
/// limit first, then the highest values in the order of the metrics.
HtmlTable functionsTable(MetricReport report) {
  final metrics = Metric.of(MetricUnit.function);
  final entries = _worstFirst(_entriesOf(report, (file) => file.functions));
  return HtmlTable(
    table: 'functions',
    title: 'Functions',
    columns: [
      (heading: 'Function', key: 'name', numeric: false, note: null),
      for (final metric in metrics)
        (
          heading: _shortHeadings[metric] ?? headingOf(metric),
          key: metric.name,
          numeric: true,
          note: limitWords(report.limitOf(metric)),
        ),
      (heading: 'File', key: 'place', numeric: false, note: null),
    ],
    rows: [
      for (final entry in entries)
        '<tr data-i="${entry.index}">${nameCell(entry.item.name)}'
            '${_valuesOf(entry, metrics)}'
            '${placeCell(entry.file.path, entry.item.line)}</tr>',
    ],
  );
}

/// The table of the classes of [report], the most methods first.
HtmlTable classesTable(MetricReport report) {
  final entries = _worstFirst(_entriesOf(report, (file) => file.classes));
  return HtmlTable(
    table: 'classes',
    title: 'Classes',
    columns: [
      (heading: 'Class', key: 'name', numeric: false, note: null),
      (heading: 'Kind', key: 'kind', numeric: false, note: null),
      (
        heading: 'Methods',
        key: Metric.methodsPerClass.name,
        numeric: true,
        note: limitWords(report.limitOf(Metric.methodsPerClass)),
      ),
      (heading: 'File', key: 'place', numeric: false, note: null),
    ],
    rows: [
      for (final entry in entries)
        '<tr data-i="${entry.index}">${nameCell(entry.item.name)}'
            '<td>${_kindWords[entry.item.kind] ?? ''}</td>'
            '${_valuesOf(entry, const [Metric.methodsPerClass])}'
            '${placeCell(entry.file.path, entry.item.line)}</tr>',
    ],
  );
}

/// The table of the files of [report], the most values over their limit
/// first, then the longest, with the code lines of each; with a column of
/// the share of the coverable lines of each file that ran where a coverage
/// report was given, and one of the duplicated lines of each file where
/// `duplicated_code` is on.
HtmlTable filesTable(MetricReport report) {
  final measures = (
    coverage: coverageByPath(report),
    duplication: duplicationByPath(report),
  );
  return HtmlTable(
    table: 'files',
    title: 'Files',
    columns: _fileColumns(report, measures),
    rows: [
      for (final (index, file) in _filesWorstFirst(report))
        _fileRow(index, file, measures),
    ],
  );
}

/// The files of [report], each with its index in the data, the most values
/// over their limit first, then the longest, and else in the order of the
/// data.
List<(int, FileMetrics)> _filesWorstFirst(MetricReport report) =>
    report.files.indexed.toList()..sort((a, b) {
      final byOver = overIn(b.$2).compareTo(overIn(a.$2));
      if (byOver != 0) return byOver;
      final byLength = b.$2.fileLength.value.compareTo(a.$2.fileLength.value);
      return byLength != 0 ? byLength : a.$1.compareTo(b.$1);
    });

/// The columns of the table of the files of [report], with those of the
/// [measures] the report holds.
List<HtmlColumn> _fileColumns(MetricReport report, _FileMeasures measures) => [
  (heading: 'File', key: 'path', numeric: false, note: null),
  (
    heading: 'Lines',
    key: Metric.fileLength.name,
    numeric: true,
    note: limitWords(report.limitOf(Metric.fileLength)),
  ),
  (heading: 'Code lines', key: 'codeLines', numeric: true, note: null),
  (heading: 'Functions', key: 'functions', numeric: true, note: null),
  (heading: 'Over limit', key: 'over', numeric: true, note: 'values'),
  if (measures.coverage != null)
    (heading: 'Coverage', key: 'coverage', numeric: true, note: 'lines run'),
  if (measures.duplication != null)
    (heading: 'Duplicated', key: 'duplication', numeric: true, note: 'lines'),
];

/// The measures of the files that have a column of their own where the
/// report holds them, each by the path of a file: the coverage, and the
/// duplicated code.
typedef _FileMeasures = ({
  Map<String, FileCoverage>? coverage,
  Map<String, FileDuplication>? duplication,
});

/// The row of [file] at [index], with its cells of the [measures] the
/// report holds.
String _fileRow(int index, FileMetrics file, _FileMeasures measures) {
  final (:coverage, :duplication) = measures;
  final length = valueCell(
    file.fileLength,
    limitExcluded: file.limitsExcluded.contains(Metric.fileLength),
  );
  final over = overCountCell(
    overIn(file),
    suppressed: suppressedIn(file),
    takenOver: takenOverIn(file),
  );
  return '<tr data-i="$index"><td class="path">${breakable(file.path)}</td>'
      '$length<td class="n">${grouped(file.codeLines)}</td>'
      '<td class="n">${grouped(file.functions.length)}</td>'
      '$over'
      '${coverage == null ? '' : coverageCell(coverage[file.path])}'
      '${duplication == null ? '' : duplicationCell(duplication[file.path])}'
      '</tr>';
}

String _valuesOf(_Entry entry, List<Metric> metrics) => [
  for (final metric in metrics)
    if (entry.item.values[metric] case final value?)
      valueCell(
        value,
        limitExcluded: entry.file.limitsExcluded.contains(metric),
      )
    else
      '<td class="n"></td>',
].join();

List<_Entry> _entriesOf(
  MetricReport report,
  List<MeasuredDeclaration> Function(FileMetrics file) of,
) {
  var index = 0;
  return [
    for (final file in report.files)
      for (final item in of(file)) (index: index++, file: file, item: item),
  ];
}

/// [entries] the most values over their limit first, then the highest
/// values in the order of the metrics, and else in the order of the data.
List<_Entry> _worstFirst(List<_Entry> entries) {
  int overOf(_Entry entry) =>
      entry.item.values.values.where((value) => value.isOverLimit).length;
  return entries.toList()..sort((a, b) {
    final byOver = overOf(b).compareTo(overOf(a));
    if (byOver != 0) return byOver;
    for (final metric in Metric.values) {
      final higher = b.item.values[metric]?.value ?? 0;
      final by = higher.compareTo(a.item.values[metric]?.value ?? 0);
      if (by != 0) return by;
    }
    return a.index.compareTo(b.index);
  });
}

const Map<Metric, String> _shortHeadings = {
  Metric.cyclomaticComplexity: 'Cyclomatic',
  Metric.cognitiveComplexity: 'Cognitive',
  Metric.functionLength: 'Length',
  Metric.nestingDepth: 'Nesting',
  Metric.parameterCount: 'Parameters',
};

const Map<ClassKind, String> _kindWords = {
  ClassKind.classDeclaration: 'class',
  ClassKind.mixinDeclaration: 'mixin',
  ClassKind.extensionDeclaration: 'extension',
  ClassKind.enumDeclaration: 'enum',
  ClassKind.extensionTypeDeclaration: 'extension type',
};
