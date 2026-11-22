/// Inputs of the gate decision built by hand, for its tests.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';

import 'results.dart';

/// Where the tests have the full report written.
const reportPath = '.dart_tool/assay/reports/gate-changed.txt';

/// The input of a gate decision with the parts given, and nothing else.
///
/// The merged analysis result is made of [files], [compileErrors],
/// [violations], [suppressions] and [analysisConfigurationErrors].
GateInput gateInput({
  ResultScope scope = ResultScope.changed,
  List<ResultFile> files = const [],
  List<CompileError> compileErrors = const [],
  List<ResultViolation> violations = const [],
  List<ResultSuppression> suppressions = const [],
  List<ResultConfigurationError> analysisConfigurationErrors = const [],
  List<String> changedFiles = const [],
  List<NewSuppression> newSuppressions = const [],
  List<ConfigurationChange> configurationChanges = const [],
  GateBaseline? baseline,
  WholeProjectResults? wholeProject,
  List<ResultConfigurationError> configurationErrors = const [],
  bool packagesNotFetched = false,
  DeliveredRecord? delivered,
}) => GateInput(
  scope: scope,
  analysis: resultOf(
    preset: 'core',
    rulesOn: const ['avoid_dynamic'],
    configurationErrors: analysisConfigurationErrors,
    files: files,
    compileErrors: compileErrors,
    violations: violations,
    suppressions: suppressions,
  ),
  changedFiles: changedFiles,
  newSuppressions: newSuppressions,
  configurationChanges: configurationChanges,
  baseline: baseline,
  wholeProject: wholeProject ?? WholeProjectResults.none,
  configurationErrors: configurationErrors,
  packagesNotFetched: packagesNotFetched,
  delivered: delivered ?? DeliveredRecord.empty,
  reportPath: reportPath,
);

/// A file that compiles.
ResultFile judged(String path) =>
    ResultFile(path: path, status: FileStatus.judged);

/// A file that does not compile.
ResultFile notJudged(String path) =>
    ResultFile(path: path, status: FileStatus.notJudged);

/// A compile error in [file].
CompileError compileErrorIn(
  String file, {
  int line = 3,
  int column = 15,
  String code = 'invalid_assignment',
  String message = "A value of type 'String' can't be assigned to 'int'.",
}) => CompileError(
  file: file,
  range: rangeAt(line, column, column + 4),
  code: code,
  message: message,
);

/// A violation of [rule] in [file]. Its fingerprint is its own as long as
/// no other violation of [rule] in [file] starts on [line].
ResultViolation violationIn(
  String file, {
  int line = 12,
  int column = 9,
  String rule = 'avoid_dynamic',
  Tier tier = Tier.blocking,
  ViolationSource source = ViolationSource.assay,
  String message = 'The type is dynamic.',
  String howToFix = 'Name the type.',
  bool fixAvailable = false,
}) => ResultViolation(
  rule: rule,
  source: source,
  tier: tier,
  file: file,
  range: rangeAt(line, column, column + 7),
  message: message,
  howToFix: howToFix,
  fingerprint: Fingerprint(
    rule: rule,
    file: file,
    lineDigest: 'the line $line',
    ordinal: 0,
  ),
  fixAvailable: fixAvailable,
);

/// An advisory violation in [file].
ResultViolation advisoryIn(
  String file, {
  int line = 40,
  String rule = 'max_function_length',
  String message = 'The function is 72 lines long; the limit is 60.',
  String howToFix = 'Split the function.',
}) => violationIn(
  file,
  line: line,
  column: 1,
  rule: rule,
  tier: Tier.advisory,
  message: message,
  howToFix: howToFix,
);

/// A result of a cross-file check in [file].
ResultViolation crossFileIn(
  String file, {
  int line = 5,
  String rule = 'unused_code',
  String message = 'Nothing uses this function.',
  String howToFix = 'Remove it, or use it.',
}) => violationIn(
  file,
  line: line,
  column: 1,
  rule: rule,
  tier: Tier.advisory,
  source: ViolationSource.crossFile,
  message: message,
  howToFix: howToFix,
);

/// A suppression of [code] that the change added on [line] of [file].
NewSuppression newSuppressionIn(
  String file, {
  int line = 20,
  String code = 'assay/avoid_dynamic',
  bool justified = true,
  SuppressionScope scope = SuppressionScope.line,
}) => NewSuppression(
  file: file,
  suppression: Suppression(
    line: line,
    column: 3,
    scope: scope,
    appliesToLine: scope == SuppressionScope.line ? line + 1 : null,
    codes: [code],
    isJustified: justified,
  ),
  identity: 'the suppression of $code on line $line of $file',
);

/// [added], a suppression the change added, as the analysis result records
/// it among the suppressions of its file.
ResultSuppression recorded(NewSuppression added) =>
    ResultSuppression(file: added.file, suppression: added.suppression);

/// A baseline that [added] entries were added to by the change, with the
/// growth record of that addition, and that knows the violations [known].
GateBaseline baselineWith({
  List<ResultViolation> known = const [],
  int added = 0,
}) => GateBaseline(
  known: [for (final violation in known) violation.fingerprint],
  growth: [
    for (var index = 0; index < added; index++)
      BaselineGrowthEntry(
        fingerprint: Fingerprint(
          rule: 'avoid_dynamic',
          file: 'lib/grown_$index.dart',
          lineDigest: 'd0',
          ordinal: 0,
        ),
        addedIn: 2,
      ),
  ],
  growthRecords: [
    if (added > 0)
      BaselineGrowthRecord(
        seq: 2,
        at: DateTime.utc(2026, 11, 22, 10),
        added: added,
      ),
  ],
);

/// A result of the gate judged against a baseline, in [scope]: in
/// `lib/old.dart`, a changed file, a blocking violation on line 3 that the
/// baseline knows and one on line 4 that it does not, and in
/// `lib/untouched.dart` a result of a cross-file check that it knows.
AssayResult gateResultAgainstBaseline(ResultScope scope) {
  final known = violationIn('lib/old.dart', line: 3);
  final crossFile = crossFileIn('lib/untouched.dart');
  return decideGate(
    gateInput(
      scope: scope,
      files: [judged('lib/old.dart')],
      changedFiles: ['lib/old.dart'],
      violations: [known, violationIn('lib/old.dart', line: 4)],
      baseline: baselineWith(known: [known, crossFile]),
      wholeProject: WholeProjectResults(violations: [crossFile]),
    ),
  ).result.withBaseline(
    ResultBaseline(
      file: 'assay_baseline.json',
      size: 2,
      removedNow: 1,
      growth: const [],
      known: [known.fingerprint, crossFile.fingerprint],
    ),
  );
}

/// A configuration error.
const configurationError = ResultConfigurationError(
  file: 'analysis_options.yaml',
  key: 'assay.rules.avoid_dynamic.max',
  message: 'The rule `avoid_dynamic` has no rule parameter named `max`.',
);

/// A rule that the change switched off.
const ruleSwitchedOff = ConfigurationChange(
  key: 'assay.rules.avoid_dynamic.enabled',
  before: true,
  after: false,
);
