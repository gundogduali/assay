import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/reporters/html_coverage.dart';
import 'package:assay_cli/src/reporters/html_duplication.dart';
import 'package:assay_cli/src/reporters/json_metrics.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// The data of the HTML metric report: what the page's script sorts and
/// filters the tables by, apart from the markup that shows them.
///
/// It holds the paths of the files once, in the order of the report, and
/// for each table its columns and its rows, a row for each function, class
/// or file in the order of the report: of the files, and within a file of
/// the source. A row of the markup carries its index among these rows. A
/// file is named in a row by its index among the paths, so that the order
/// of the paths, and within a file the order of the rows, is also the order
/// of the places.
///
/// A path and a name stand in the data as the page shows them, in the form
/// [printable] gives them, so that the filter finds a row by the text it
/// shows and a column of names sorts by it.
///
/// The kind of a class is the key the result schema gives it, such as
/// `extension_type`. A file's `codeLines` is the number of its code lines,
/// and its `over` the number of its values over their limit, suppressed or
/// not. Where a coverage report was given, a file's `coverage` is the share
/// of its coverable lines that ran, in percent to one decimal as the page
/// shows it, and `null` for a file that has no coverable line or whose
/// coverage is not measured. Where `duplicated_code` is on, a file's
/// `duplication` is the number of its duplicated lines, and `null` for a
/// file the detection does not read.
Map<String, Object?> htmlData(MetricReport report) => {
  'paths': [for (final file in report.files) printable(file.path)],
  'functions': _functions(report),
  'classes': _classes(report),
  'files': _files(report),
};

Map<String, Object?> _files(MetricReport report) {
  final coverage = coverageByPath(report);
  final duplication = duplicationByPath(report);
  return {
    'columns': [
      'file',
      Metric.fileLength.name,
      'codeLines',
      'functions',
      'over',
      if (coverage != null) 'coverage',
      if (duplication != null) 'duplication',
    ],
    'rows': [
      for (final (index, file) in report.files.indexed)
        [
          index,
          file.fileLength.value,
          file.codeLines,
          file.functions.length,
          overIn(file),
          if (coverage != null) coverage[file.path]?.count.percent,
          if (duplication != null)
            duplication[file.path]?.duplicatedLines.length,
        ],
    ],
  };
}

Map<String, Object?> _functions(MetricReport report) => {
  'columns': [
    'file',
    'name',
    for (final metric in _functionMetrics) metric.name,
  ],
  'rows': [
    for (final (index, file) in report.files.indexed)
      for (final function in file.functions)
        [
          index,
          printable(function.name),
          for (final metric in _functionMetrics) function.values[metric]?.value,
        ],
  ],
};

Map<String, Object?> _classes(MetricReport report) => {
  'columns': ['file', 'name', 'kind', Metric.methodsPerClass.name],
  'rows': [
    for (final (index, file) in report.files.indexed)
      for (final declaration in file.classes)
        [
          index,
          printable(declaration.name),
          classKindKeys[declaration.kind],
          declaration.values[Metric.methodsPerClass]?.value,
        ],
  ],
};

final List<Metric> _functionMetrics = Metric.of(MetricUnit.function);

/// How many values of [file] are over their limit, suppressed or not.
int overIn(FileMetrics file) => valuesOf(file).where(_isOver).length;

/// How many values of [file] are over their limit and silenced by a
/// suppression.
int suppressedIn(FileMetrics file) =>
    valuesOf(file).where((value) => _isOver(value) && value.suppressed).length;

/// How many values of [file] are over their limit and taken over by the
/// violation of another limit rule.
int takenOverIn(FileMetrics file) => valuesOf(
  file,
).where((value) => _isOver(value) && value.takenOverBy != null).length;

bool _isOver(MeasuredValue value) => value.isOverLimit;

/// Every value of [file]: of the file, of its classes and of its functions.
Iterable<MeasuredValue> valuesOf(FileMetrics file) => [
  file.fileLength,
  for (final declaration in [...file.classes, ...file.functions])
    ...declaration.values.values,
];
