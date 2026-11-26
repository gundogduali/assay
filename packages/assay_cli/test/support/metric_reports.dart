/// Results of the metric report built by hand, for the tests of the
/// reporters.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/duplicated_regions.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';

import 'violations.dart';

/// The limits of the strict preset: a function length and a file length
/// limit that are not in effect in the test directory, and none for
/// methods per class.
final strictLimits = [
  const MetricLimit(Metric.cyclomaticComplexity, max: Limit(10)),
  const MetricLimit(Metric.cognitiveComplexity, max: Limit(15)),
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
/// over its limit is [suppressed] or not, or taken over by the violation
/// of the rule named [takenOverBy].
MeasuredValue measured(
  int value, {
  int? max,
  bool suppressed = false,
  String? takenOverBy,
}) => MeasuredValue(
  value,
  limit: max == null ? const Limit.none() : Limit(max),
  suppressed: suppressed,
  takenOverBy: takenOverBy,
);

/// The function [name], named at [line] and column 3, with its cyclomatic
/// complexity, cognitive complexity, length, nesting depth and parameter
/// count in [values], under the strict limits; [noLength] says that its
/// length has no limit.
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
    Metric.cognitiveComplexity: measured(values[1], max: 15),
    Metric.functionLength: measured(values[2], max: noLength ? null : 40),
    Metric.nestingDepth: measured(values[3], max: 3),
    Metric.parameterCount: measured(values[4], max: 4),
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

/// A metric report under the strict limits: `lib/cart.dart` of 100 code
/// lines with a class and two functions, one over the complexity limit and
/// one over the parameter limit with a suppression; `test/cart_test.dart`
/// of 380 code lines, where the two length limits are not in effect, with a
/// long `main`; and `lib/broken.dart`, which does not compile. With
/// [coverage] the report holds that line coverage, such as [cartCoverage],
/// and with [duplication] that duplicated code, such as [cartDuplication].
AssayResult metricReportResult({
  ProjectCoverage? coverage,
  ReportedDuplication? duplication,
}) => metricResultOf(
  MetricReport(
    limits: strictLimits,
    coverage: coverage,
    duplication: duplication,
    files: [
      FileMetrics(
        path: 'lib/cart.dart',
        fileLength: measured(120, max: 400),
        codeLines: 100,
        classes: [classWith('Cart', 3, 2)],
        functions: [
          functionWith('Cart.total', 5, [12, 14, 30, 2, 1]),
          MeasuredDeclaration(
            name: 'Cart.add',
            line: 40,
            column: 3,
            values: {
              Metric.cyclomaticComplexity: measured(2, max: 10),
              Metric.cognitiveComplexity: measured(1, max: 15),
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
        codeLines: 380,
        limitsExcluded: const [Metric.functionLength, Metric.fileLength],
        classes: const [],
        functions: [
          functionWith('main', 3, [1, 0, 80, 0, 0], noLength: true),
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

/// A metric report under the strict limits of one file, `lib/deep.dart`:
/// `deep` is over the cognitive, the cyclomatic and the nesting limits,
/// and the violation of `max_cognitive_complexity` takes over the other
/// two; `flat` is over the cyclomatic limit alone, which it is reported
/// for; `quiet` is over the cognitive and the nesting limits, and a
/// suppression silences its cognitive violation, which still takes over
/// the nesting one.
AssayResult takenOverReportResult() => metricResultOf(
  MetricReport(
    limits: strictLimits,
    files: [
      FileMetrics(
        path: 'lib/deep.dart',
        fileLength: measured(60, max: 400),
        codeLines: 50,
        classes: const [],
        functions: [
          MeasuredDeclaration(
            name: 'deep',
            line: 3,
            column: 5,
            values: {
              Metric.cyclomaticComplexity: measured(
                12,
                max: 10,
                takenOverBy: 'max_cognitive_complexity',
              ),
              Metric.cognitiveComplexity: measured(22, max: 15),
              Metric.functionLength: measured(20, max: 40),
              Metric.nestingDepth: measured(
                4,
                max: 3,
                takenOverBy: 'max_cognitive_complexity',
              ),
              Metric.parameterCount: measured(1, max: 4),
            },
          ),
          functionWith('flat', 30, [11, 1, 12, 1, 1]),
          MeasuredDeclaration(
            name: 'quiet',
            line: 45,
            column: 5,
            values: {
              Metric.cyclomaticComplexity: measured(6, max: 10),
              Metric.cognitiveComplexity: measured(
                16,
                max: 15,
                suppressed: true,
              ),
              Metric.functionLength: measured(12, max: 40),
              Metric.nestingDepth: measured(
                4,
                max: 3,
                takenOverBy: 'max_cognitive_complexity',
              ),
              Metric.parameterCount: measured(0, max: 4),
            },
          ),
        ],
      ),
    ],
  ),
  files: const [ResultFile(path: 'lib/deep.dart', status: FileStatus.judged)],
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

/// The coverage of the file [path], which the report lists, by a coverage
/// report: [covered] of its [coverable] lines ran, the first ones, and
/// coverage-ignore comments took [ignored] more out.
FileCoverage fileCoverage(
  String path, {
  required int coverable,
  required int covered,
  int ignored = 0,
}) => FileCoverage(
  path: path,
  coverable: {for (var line = 1; line <= coverable; line++) line},
  covered: {for (var line = 1; line <= covered; line++) line},
  ignored: {
    for (var line = coverable + 1; line <= coverable + ignored; line++) line,
  },
  inReport: true,
  stale: false,
);

/// The coverage of the file [path], which the report does not list: none
/// of its [coverable] lines ran.
FileCoverage unlistedFile(String path, {required int coverable}) =>
    FileCoverage(
      path: path,
      coverable: {for (var line = 1; line <= coverable; line++) line},
      covered: const {},
      ignored: const {},
      inReport: false,
      stale: false,
    );

/// [file] as the coverage of a file modified after the report was written.
FileCoverage staleFile(FileCoverage file) => FileCoverage(
  path: file.path,
  coverable: file.coverable,
  covered: file.covered,
  ignored: file.ignored,
  inReport: file.inReport,
  stale: true,
);

/// The line coverage of the files under `lib/` of [metricReportResult] by
/// the report `coverage/lcov.info`: `lib/broken.dart`, which no test
/// loaded, none of 4 lines; `lib/cart.dart`, stale, 30 of 40 lines, with 2
/// lines a coverage-ignore comment takes out; and one file of the project
/// that is not measured, two outside it and one under `lib/` that is no
/// longer there, which the report lists.
ProjectCoverage cartCoverage() => ProjectCoverage(
  report: 'coverage/lcov.info',
  files: [
    unlistedFile('lib/broken.dart', coverable: 4),
    staleFile(
      fileCoverage('lib/cart.dart', coverable: 40, covered: 30, ignored: 2),
    ),
  ],
  leftOut: 1,
  outsideProject: 2,
  gone: const ['lib/old_cart.dart'],
  goneMeasured: const ['lib/old_cart.dart'],
);

/// The thresholds of the detection of duplicated code by default.
const defaultCloneSettings = CloneSettings(minTokens: 100, minLines: 10);

/// The duplication of a file of [codeLines] code lines, the first
/// [duplicated] of which lie in [regions] regions, each of which names one
/// other place, in `lib/other.dart`.
FileDuplication fileDuplication({
  required int codeLines,
  int duplicated = 0,
  int regions = 1,
}) => FileDuplication(
  codeLineNumbers: [for (var line = 1; line <= codeLines; line++) line],
  duplicatedLines: {for (var line = 1; line <= duplicated; line++) line},
  regions: [
    if (duplicated > 0)
      for (var region = 0; region < regions; region++)
        DuplicatedRegion(
          range: rangeAt(1, 1, 2),
          codeLines: const [1],
          places: [CodePlace(path: 'lib/other.dart', range: rangeAt(1, 1, 2))],
        ),
  ],
);

/// The duplicated code of the files under `lib/` of [metricReportResult]
/// under the default thresholds: 32 of the 100 code lines of
/// `lib/cart.dart`, in two regions, copies of two blocks.
ReportedDuplication cartDuplication() => ReportedDuplication(
  settings: defaultCloneSettings,
  files: {
    'lib/cart.dart': fileDuplication(
      codeLines: 100,
      duplicated: 32,
      regions: 2,
    ),
  },
  blocks: 2,
);
