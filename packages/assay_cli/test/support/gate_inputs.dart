/// Inputs of the gate decision built by hand, for its tests.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/coverage_ignores.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';

import 'results.dart';
import 'violations.dart';

/// Where the tests have the full report written.
const reportPath = '.dart_tool/assay/reports/gate-changed.txt';

/// The parts of an input of a gate decision built by hand: what is not
/// given is empty, and the judgement is the one of a change.
final class InputParts {
  /// Creates the parts of an input.
  const InputParts({
    this.scope = ResultScope.changed,
    this.files = const [],
    this.compileErrors = const [],
    this.violations = const [],
    this.suppressions = const [],
    this.analysisConfigurationErrors = const [],
    this.changedFiles = const [],
    this.newSuppressions = const [],
    this.newCoverageIgnores = const [],
    this.configurationChanges = const [],
    this.baseline,
    this.wholeProject,
    this.configurationErrors = const [],
    this.packagesNotFetched = false,
    this.standing,
    this.conditions = const [],
    this.coverage,
  });

  /// What the gate judges.
  final ResultScope scope;

  /// What the merged analysis result is made of: its files, its compile
  /// errors, its violations, its suppressions and the errors of its
  /// configuration.
  final List<ResultFile> files;
  final List<CompileError> compileErrors;
  final List<ResultViolation> violations;
  final List<ResultSuppression> suppressions;
  final List<ResultConfigurationError> analysisConfigurationErrors;

  /// The change under judgement: its changed files, the suppressions and
  /// the coverage-ignore comments it added and what it changed of the
  /// configuration.
  final List<String> changedFiles;
  final List<NewSuppression> newSuppressions;
  final List<NewCoverageIgnore> newCoverageIgnores;
  final List<ConfigurationChange> configurationChanges;

  /// What the baseline says, and the whole-project results.
  final GateBaseline? baseline;
  final WholeProjectResults? wholeProject;

  /// The configuration errors that something else than the analysis found,
  /// and whether the packages of the project are not fetched.
  final List<ResultConfigurationError> configurationErrors;
  final bool packagesNotFetched;

  /// The cross-file mark the change is judged against.
  final CrossFileMark? standing;

  /// What became of the gate conditions, and the coverage the gate was
  /// given.
  final List<ConditionOutcome> conditions;
  final GateCoverage? coverage;

  /// The input of a gate decision with these parts, and nothing else.
  GateInput get input => GateInput(
    scope: scope,
    analysis: ResultParts(
      preset: 'core',
      rulesOn: const ['avoid_dynamic'],
      configurationErrors: analysisConfigurationErrors,
      files: files,
      compileErrors: compileErrors,
      violations: violations,
      suppressions: suppressions,
    ).result,
    changedFiles: changedFiles,
    newSuppressions: newSuppressions,
    newCoverageIgnores: newCoverageIgnores,
    configurationChanges: configurationChanges,
    baseline: baseline,
    wholeProject: wholeProject ?? WholeProjectResults.none,
    configurationErrors: configurationErrors,
    packagesNotFetched: packagesNotFetched,
    standing: standing,
    conditions: conditions,
    coverage: coverage,
    reportPath: reportPath,
  );
}

/// A file that compiles.
ResultFile judged(String path) =>
    ResultFile(path: path, status: FileStatus.judged);

/// A file that does not compile.
ResultFile notJudged(String path) =>
    ResultFile(path: path, status: FileStatus.notJudged);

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

/// A coverage-ignore comment of [kind] that the change added on [line] of
/// [file], at column 3.
NewCoverageIgnore newCoverageIgnoreIn(
  String file, {
  int line = 30,
  CoverageIgnoreKind kind = CoverageIgnoreKind.line,
}) => NewCoverageIgnore(
  file: file,
  ignore: CoverageIgnore(
    kind: kind,
    line: line,
    column: 3,
    takesOut: kind == CoverageIgnoreKind.line
        ? (first: line, last: line)
        : null,
  ),
  identity: 'the coverage:ignore-${kind.name} on line $line of $file',
);

/// The outcome of a condition on coverage over [on] with the threshold
/// [least], judged: of [status], with [lines] counted, the covered ones of
/// the coverable ones.
ConditionOutcome conditionOn(
  ConditionTarget on, {
  required (int, int) lines,
  num least = 80,
  ConditionStatus status = ConditionStatus.passed,
}) => ConditionOutcome(
  metric: 'coverage',
  on: on,
  least: least,
  status: status,
  count: CoverageCount(coverable: lines.$2, covered: lines.$1),
);

/// The outcome of a condition on coverage over [on] with the threshold
/// [least] that was not judged, for the reason [why], with nothing
/// counted.
ConditionOutcome notJudgedOn(
  ConditionTarget on,
  String why, {
  num least = 80,
}) => ConditionOutcome(
  metric: 'coverage',
  on: on,
  least: least,
  status: ConditionStatus.notJudged,
  why: why,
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
    InputParts(
      scope: scope,
      files: [judged('lib/old.dart')],
      changedFiles: ['lib/old.dart'],
      violations: [known, violationIn('lib/old.dart', line: 4)],
      baseline: baselineWith(known: [known, crossFile]),
      wholeProject: WholeProjectResults(violations: [crossFile]),
    ).input,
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
