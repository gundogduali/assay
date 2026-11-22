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

/// A compile error on [line] of [file].
CompileError compileErrorIn(
  String file, {
  int line = 3,
  String code = 'invalid_assignment',
  String message = "A value of type 'String' can't be assigned to 'int'.",
}) => CompileError(
  file: file,
  range: rangeAt(line, 15, 19),
  code: code,
  message: message,
);

/// What a violation built by hand reports: the rule it is of, with the
/// tier of the rule and where the violation comes from, what it says and
/// how to fix it.
final class Reported {
  /// What a blocking violation of `avoid_dynamic` reports, with the parts
  /// given in place of its own.
  const Reported({
    this.rule = 'avoid_dynamic',
    this.tier = Tier.blocking,
    this.source = ViolationSource.assay,
    this.message = 'The type is dynamic.',
    this.howToFix = 'Name the type.',
    this.fixAvailable = false,
  });

  /// What an advisory violation of `max_function_length` reports, with the
  /// parts given in place of its own.
  const Reported.advisory({
    this.rule = 'max_function_length',
    this.message = 'The function is 72 lines long; the limit is 60.',
    this.howToFix = 'Split the function.',
  }) : tier = Tier.advisory,
       source = ViolationSource.assay,
       fixAvailable = false;

  /// What a result of the cross-file check `unused_code` reports, with the
  /// parts given in place of its own.
  const Reported.crossFile({
    this.rule = 'unused_code',
    this.message = 'Nothing uses this function.',
    this.howToFix = 'Remove it, or use it.',
  }) : tier = Tier.advisory,
       source = ViolationSource.crossFile,
       fixAvailable = false;

  /// The name of the rule.
  final String rule;

  /// The tier of the rule.
  final Tier tier;

  /// Where the violation comes from.
  final ViolationSource source;

  /// What the violation says.
  final String message;

  /// How to fix it.
  final String howToFix;

  /// Whether a fix can be applied by a tool.
  final bool fixAvailable;
}

/// A violation in [file] that reports [of]: a blocking one of
/// `avoid_dynamic` unless given. Its fingerprint is its own as long as no
/// other violation of the same rule in [file] starts on [line].
ResultViolation violationIn(
  String file, {
  int line = 12,
  int column = 9,
  Reported of = const Reported(),
}) => ResultViolation(
  rule: of.rule,
  source: of.source,
  tier: of.tier,
  file: file,
  range: rangeAt(line, column, column + 7),
  message: of.message,
  howToFix: of.howToFix,
  fingerprint: Fingerprint(
    rule: of.rule,
    file: file,
    lineDigest: 'the line $line',
    ordinal: 0,
  ),
  fixAvailable: of.fixAvailable,
);

/// An advisory violation in [file].
ResultViolation advisoryIn(
  String file, {
  int line = 40,
  Reported of = const Reported.advisory(),
}) => violationIn(file, line: line, column: 1, of: of);

/// A result of a cross-file check in [file].
ResultViolation crossFileIn(
  String file, {
  int line = 5,
  Reported of = const Reported.crossFile(),
}) => violationIn(file, line: line, column: 1, of: of);

/// [suppression], which the change added in [file].
NewSuppression newSuppression(String file, Suppression suppression) =>
    NewSuppression(
      file: file,
      suppression: suppression,
      identity:
          'the suppression of ${suppression.codes.join(', ')} on line '
          '${suppression.line} of $file',
    );

/// A suppression of [code] for one location that the change added on
/// [line] of [file].
NewSuppression newSuppressionIn(
  String file, {
  int line = 20,
  String code = 'assay/avoid_dynamic',
  bool justified = true,
}) => newSuppression(
  file,
  Suppression(
    line: line,
    column: 3,
    scope: SuppressionScope.line,
    appliesToLine: line + 1,
    codes: [code],
    isJustified: justified,
  ),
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
