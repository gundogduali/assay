/// Results of the metric report built by hand, for the tests of the
/// reporters.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';

import 'violations.dart';

/// The limits of the strict preset: a function length and a file length
/// limit that are not in effect in the test directory.
final strictLimits = [
  const MetricLimit(Metric.cyclomaticComplexity, max: Limit(10)),
  const MetricLimit(
    Metric.functionLength,
    max: Limit(40),
    exclude: ['test/**'],
  ),
  const MetricLimit(Metric.nestingDepth, max: Limit(3)),
  const MetricLimit(Metric.parameterCount, max: Limit(4)),
  const MetricLimit(Metric.methodsPerClass),
  const MetricLimit(Metric.fileLength, max: Limit(400), exclude: ['test/**']),
];

/// The value [value] under the limit [max], none unless given; a value
/// over its limit is [suppressed] or not.
MeasuredValue measured(int value, {int? max, bool suppressed = false}) =>
    MeasuredValue(
      value,
      limit: max == null ? const Limit.none() : Limit(max),
      suppressed: suppressed,
    );

/// The function [name], named at [line] and column 3, with its cyclomatic
/// complexity, length, nesting depth and parameter count in [values], under
/// the strict limits; [noLength] says that its length has no limit.
MeasuredDeclaration functionWith(
  String name,
  int line,
  List<int> values, {
  bool noLength = false,
}) => MeasuredDeclaration(
  name: name,
  line: line,
  column: 3,
  values: {
    Metric.cyclomaticComplexity: measured(values[0], max: 10),
    Metric.functionLength: measured(values[1], max: noLength ? null : 40),
    Metric.nestingDepth: measured(values[2], max: 3),
    Metric.parameterCount: measured(values[3], max: 4),
  },
);

/// The class [name] at [line], with [methods] methods.
MeasuredDeclaration classWith(String name, int line, int methods) =>
    MeasuredDeclaration(
      name: name,
      kind: ClassKind.classDeclaration,
      line: line,
      column: 7,
      values: {Metric.methodsPerClass: measured(methods)},
    );

/// A metric report under the strict limits: `lib/cart.dart` with a class
/// and two functions, one over the complexity limit and one over the
/// parameter limit with a suppression; `test/cart_test.dart`, where the two
/// length limits are not in effect, with a long `main`; and
/// `lib/broken.dart`, which does not compile.
AssayResult metricReportResult() => metricResultOf(
  MetricReport(
    limits: strictLimits,
    files: [
      FileMetrics(
        path: 'lib/cart.dart',
        fileLength: measured(120, max: 400),
        classes: [classWith('Cart', 3, 2)],
        functions: [
          functionWith('Cart.total', 5, [12, 30, 2, 1]),
          MeasuredDeclaration(
            name: 'Cart.add',
            line: 40,
            column: 3,
            values: {
              Metric.cyclomaticComplexity: measured(2, max: 10),
              Metric.functionLength: measured(3, max: 40),
              Metric.nestingDepth: measured(0, max: 3),
              Metric.parameterCount: measured(5, max: 4, suppressed: true),
            },
          ),
        ],
      ),
      FileMetrics(
        path: 'test/cart_test.dart',
        fileLength: measured(420),
        limitsExcluded: const [Metric.functionLength, Metric.fileLength],
        classes: const [],
        functions: [
          functionWith('main', 3, [1, 80, 0, 0], noLength: true),
        ],
      ),
    ],
  ),
  files: const [
    ResultFile(path: 'lib/broken.dart', status: FileStatus.notJudged),
    ResultFile(path: 'lib/cart.dart', status: FileStatus.judged),
    ResultFile(path: 'test/cart_test.dart', status: FileStatus.judged),
  ],
  compileErrors: [
    CompileError(
      file: 'lib/broken.dart',
      range: rangeAt(1, 17, 23),
      code: 'return_of_invalid_type',
      message: "A value of type 'String' can't be returned.",
    ),
  ],
);

/// The result of the metric report [metrics] of [files], with
/// [compileErrors] and [configurationErrors], under the strict preset.
AssayResult metricResultOf(
  MetricReport metrics, {
  List<ResultFile> files = const [],
  List<CompileError> compileErrors = const [],
  List<ResultConfigurationError> configurationErrors = const [],
}) => AssayResult(
  command: 'metrics',
  scope: ResultScope.project,
  configuration: ResultConfiguration(
    optionsFile: 'analysis_options.yaml',
    preset: 'strict',
    presetIsDevelopmentVariant: false,
    rulesOn: const [],
    rulesOff: const [],
    errors: configurationErrors,
  ),
  files: files,
  compileErrors: compileErrors,
  violations: const [],
  hiddenViolations: const [],
  suppressions: const [],
  metrics: metrics,
);
