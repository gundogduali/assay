import 'package:assay/assay.dart';
import 'package:assay_cli/src/reporters/json_coverage.dart';
import 'package:assay_cli/src/reporters/json_duplication.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/metric_values.dart';

/// [report] as the `metrics` field of the result schema holds it: the
/// limit and the summary of each metric, and every value by file, class and
/// function with the code lines of each file; the line coverage where a
/// coverage report was given, see [coverageJson]; and the duplicated code
/// where the check `duplicated_code` is on, see [duplicationJson].
///
/// A metric is named by its key, the name of the field that holds its
/// value: `cyclomaticComplexity`, `cognitiveComplexity`, `functionLength`,
/// `nestingDepth`, `parameterCount`, `methodsPerClass` and `fileLength`. A
/// value whose violation another limit rule takes over names that rule in
/// `takenOverBy`, which other values leave out.
Map<String, Object?> metricsJson(MetricReport report) => {
  'limits': [
    for (final limit in report.limits)
      {
        'metric': limit.metric.name,
        'unit': _unitKeys[limit.metric.unit],
        'rule': limit.metric.limitRule,
        'max': limit.max.max,
        'exclude': limit.exclude,
      },
  ],
  'summaries': [
    for (final summary in report.summaries)
      {
        'metric': summary.metric.name,
        'measured': summary.measured,
        'highest': switch (summary.highest) {
          final highest? => _item(highest),
          null => null,
        },
        'overLimit': summary.overLimit,
        'suppressed': summary.suppressed,
        'takenOver': summary.takenOver,
      },
  ],
  'files': [for (final file in report.files) _file(file)],
  if (report.coverage case final coverage?) 'coverage': coverageJson(coverage),
  if (report.duplication case final duplication?)
    'duplication': duplicationJson(duplication),
};

const Map<MetricUnit, String> _unitKeys = {
  MetricUnit.function: 'function',
  MetricUnit.classDeclaration: 'class',
  MetricUnit.file: 'file',
};

/// The key the result schema gives each kind of class.
const Map<ClassKind, String> classKindKeys = {
  ClassKind.classDeclaration: 'class',
  ClassKind.mixinDeclaration: 'mixin',
  ClassKind.extensionDeclaration: 'extension',
  ClassKind.enumDeclaration: 'enum',
  ClassKind.extensionTypeDeclaration: 'extension_type',
};

Map<String, Object?> _file(FileMetrics file) => {
  'path': file.path,
  'limitsExcluded': [
    for (final metric in Metric.values)
      if (file.limitsExcluded.contains(metric)) metric.name,
  ],
  Metric.fileLength.name: _value(file.fileLength),
  'codeLines': file.codeLines,
  'classes': [
    for (final declaration in file.classes)
      {
        'name': declaration.name,
        'kind': classKindKeys[declaration.kind],
        'line': declaration.line,
        'column': declaration.column,
        ..._values(declaration),
      },
  ],
  'functions': [
    for (final declaration in file.functions)
      {
        'name': declaration.name,
        'line': declaration.line,
        'column': declaration.column,
        ..._values(declaration),
      },
  ],
};

Map<String, Object?> _values(MeasuredDeclaration declaration) => {
  for (final MapEntry(key: metric, :value) in declaration.values.entries)
    metric.name: _value(value),
};

Map<String, Object?> _item(MeasuredItem item) => {
  'file': item.file,
  'name': item.name,
  'line': item.line,
  'column': item.column,
  'value': item.value.value,
};

Map<String, Object?> _value(MeasuredValue value) => {
  'value': value.value,
  'limit': value.limit.max,
  'overLimit': value.isOverLimit,
  'suppressed': value.suppressed,
  'takenOverBy': ?value.takenOverBy,
};
