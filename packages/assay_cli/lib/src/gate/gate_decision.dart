import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/duplication/gate_duplication.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/gate/gate_input.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:meta/meta.dart';

/// What a decision of the gate gives.
@immutable
final class GateOutcome {
  /// Creates an outcome.
  const GateOutcome({required this.result});

  /// The result of the gate: the verdict and the ways in which it fails,
  /// with everything that was judged and the path of the full report.
  final AssayResult result;

  /// The path the full report is to be written to, relative to the project
  /// root, with forward slashes: the one the result names.
  String get reportPath => _gate.reportPath;

  /// The full report: the console form of [result] in the plain form, with
  /// nothing cut. It lists the violations that the baseline knows as well,
  /// each marked, where the report for a terminal counts them.
  String get fullReport => const ConsoleReporter.fullReport().report(result);

  GateDetails get _gate =>
      result.gate ?? (throw StateError('The result is not one of the gate.'));
}

/// Decides the gate for [input]. It is pure: it reads no file, runs no
/// engine and writes nothing.
///
/// On a change ([ResultScope.changed]) the gate fails on a blocking
/// violation in a changed file, on a changed file that does not compile, on
/// baseline growth and on a configuration error. The baseline does not
/// apply to a changed file, and nothing in any other file fails
/// the gate.
///
/// In the project judgement ([ResultScope.project]) it fails on a blocking
/// violation that the baseline does not know, on a file that does not
/// compile and on a configuration error.
///
/// In either it fails on a gate condition that failed, and, where
/// `assay.gate.fail_on_advisory` is `true`, on an advisory violation where
/// a blocking one would fail it. Under a configuration in error, where
/// nothing is judged, it lists no condition, no coverage and no
/// duplication.
///
/// Advisory violations unless `assay.gate.fail_on_advisory` says so, new
/// suppressions, new coverage-ignore comments, configuration changes,
/// whole-project results and conditions that were not judged never fail
/// it.
GateOutcome decideGate(GateInput input) {
  final judged = _Judged.of(input);
  final parts = _partsOf(input, judged);
  final configuration = input.analysis.configuration;
  return GateOutcome(
    result: AssayResult(
      command: 'gate',
      scope: input.scope,
      configuration: ResultConfiguration(
        optionsFile: configuration.optionsFile,
        preset: configuration.preset,
        presetIsDevelopmentVariant: configuration.presetIsDevelopmentVariant,
        rulesOn: configuration.rulesOn,
        rulesOff: configuration.rulesOff,
        errors: parts.configurationErrors,
        packagesNotFetched: input.packagesNotFetched,
      ),
      files: judged.files,
      compileErrors: judged.compileErrors,
      violations: judged.violations,
      hiddenViolations: judged.hiddenViolations,
      suppressions: judged.suppressions,
      gate: GateDetails(
        failedBecause: parts.failedBecause,
        inBaseline: parts.inBaseline,
        baselineGrowth: parts.baselineGrowth,
        growthRecords: parts.growthRecords,
        newSuppressions: input.newSuppressions,
        newCoverageIgnores: parts.listed.newCoverageIgnores,
        configurationChanges: input.configurationChanges,
        reportPath: input.reportPath,
        failsOnAdvisory: input.failsOnAdvisory,
        conditions: parts.listed.conditions,
        coverage: parts.listed.coverage,
        duplication: parts.listed.duplication,
        standing: input.scope == ResultScope.changed ? input.standing : null,
      ),
    ),
  );
}

/// What the gate decides for [input], whose analysis [judged] holds tidied:
/// the ways in which the gate fails, the configuration errors, what it
/// lists besides what it judged, the violations the baseline knows and how
/// the baseline grew.
_Decided _partsOf(GateInput input, _Judged judged) {
  final baseline = input.baseline;
  final configurationErrors = [
    ...input.analysis.configuration.errors,
    ...input.configurationErrors,
  ];
  final growth = baseline?.growth ?? const <BaselineGrowthEntry>[];
  final inBaseline = {
    for (final violation in judged.violations)
      if (baseline?.known.contains(violation.fingerprint) ?? false)
        violation.fingerprint,
  };
  final listed = _listedOf(input, judgedAll: configurationErrors.isEmpty);
  return (
    failedBecause: [
      ..._failuresOf(input, judged, inBaseline),
      if (configurationErrors.isNotEmpty) FailureReason.configurationError,
      if (listed.conditions.any(
        (condition) => condition.status == ConditionStatus.failed,
      ))
        FailureReason.gateCondition,
    ],
    configurationErrors: configurationErrors,
    listed: listed,
    inBaseline: inBaseline,
    baselineGrowth: growth,
    growthRecords: baseline?.growthRecords ?? const <BaselineGrowthRecord>[],
  );
}

/// What the gate decides of an input besides what it judged.
typedef _Decided = ({
  List<FailureReason> failedBecause,
  List<ResultConfigurationError> configurationErrors,
  _Listed listed,
  Set<Fingerprint> inBaseline,
  List<BaselineGrowthEntry> baselineGrowth,
  List<BaselineGrowthRecord> growthRecords,
});

/// What the gate lists of [input] besides what it judged: the
/// coverage-ignore comments the change added, none in the project
/// judgement, which judges no change; and the gate conditions with the
/// coverage and the duplication they were judged by, none of them where
/// [judgedAll] says that the configuration is in error and nothing was
/// judged.
_Listed _listedOf(GateInput input, {required bool judgedAll}) => (
  newCoverageIgnores: input.scope == ResultScope.changed
      ? input.newCoverageIgnores
      : const <NewCoverageIgnore>[],
  conditions: judgedAll ? input.conditions : const <ConditionOutcome>[],
  coverage: judgedAll ? input.coverage : null,
  duplication: judgedAll ? input.duplication : null,
);

/// What the gate lists of an input besides what it judged.
typedef _Listed = ({
  List<NewCoverageIgnore> newCoverageIgnores,
  List<ConditionOutcome> conditions,
  GateCoverage? coverage,
  GateDuplication? duplication,
});

/// The ways in which the gate fails for [input] by what was judged: a
/// blocking violation, an advisory one where the gate fails on advisory
/// violations, a file that does not compile, and on a change what the
/// change added to the baseline. [inBaseline] holds the fingerprints of
/// the violations the baseline knows, which fail nothing in the project
/// judgement. A whole-project result fails nothing.
List<FailureReason> _failuresOf(
  GateInput input,
  _Judged judged,
  Set<Fingerprint> inBaseline,
) {
  final ofAChange = input.scope == ResultScope.changed;
  bool fails(ResultViolation violation, Tier tier) =>
      violation.tier == tier &&
      !violation.source.isWholeProject &&
      (ofAChange || !inBaseline.contains(violation.fingerprint));

  return [
    if (judged.violations.any((violation) => fails(violation, Tier.blocking)))
      FailureReason.blockingViolation,
    if (input.failsOnAdvisory &&
        judged.violations.any((violation) => fails(violation, Tier.advisory)))
      FailureReason.advisoryViolation,
    if (judged.files.any(
      (file) =>
          file.status == FileStatus.notJudged && judged.isInScope(file.path),
    ))
      FailureReason.compileError,
    if (ofAChange && (input.baseline?.growth.isNotEmpty ?? false))
      FailureReason.baselineGrowth,
  ];
}

/// The analysis result and the whole-project results of an input, tidied:
/// what the gate judges and what it only reports.
final class _Judged {
  _Judged._({
    required this.files,
    required this.compileErrors,
    required this.violations,
    required this.hiddenViolations,
    required this.suppressions,
    required _Scope scope,
  }) : _scope = scope;

  factory _Judged.of(GateInput input) {
    final analysis = input.analysis;
    final wholeProject = input.wholeProject;
    final scope = _Scope(input);
    // The two engines report the same compile error alike.
    final compileErrors = <CompileError>{
      ...analysis.compileErrors,
      ...wholeProject.compileErrors,
    }.toList();
    final files = _filesOf(input, scope, {
      for (final error in compileErrors) error.file,
    });
    bool compiles(String file) => files[file]?.status != FileStatus.notJudged;
    bool isReported(ResultViolation violation) =>
        violation.source.isWholeProject ||
        (scope.holds(violation.file) && compiles(violation.file));

    return _Judged._(
      files: files.values.toList(),
      compileErrors: compileErrors,
      violations: [
        ...analysis.violations,
        ...wholeProject.violations,
      ].where(isReported).toList(),
      hiddenViolations: analysis.hiddenViolations.where(isReported).toList(),
      suppressions: [
        for (final suppression in analysis.suppressions)
          if (scope.holds(suppression.file) && compiles(suppression.file))
            suppression,
      ],
      scope: scope,
    );
  }

  /// The files of [input] the result names, by their paths: those of the
  /// analysis that are in [scope], every file of [notCompiling], which is
  /// not judged, and every file a whole-project result is in: a result of
  /// a cross-file or of a project-file check.
  static Map<String, ResultFile> _filesOf(
    GateInput input,
    _Scope scope,
    Set<String> notCompiling,
  ) {
    final files = <String, ResultFile>{
      for (final file in input.analysis.files)
        if (scope.holds(file.path))
          file.path: ResultFile(
            path: file.path,
            status: notCompiling.contains(file.path)
                ? FileStatus.notJudged
                : file.status,
            changed: scope.isChanged(file.path),
          ),
    };
    for (final file in notCompiling) {
      files[file] ??= ResultFile(
        path: file,
        status: FileStatus.notJudged,
        changed: scope.isChanged(file),
      );
    }
    // A whole-project result can be in a file that nothing else named,
    // and a result of a project-file check is in no Dart file.
    for (final violation in [
      ...input.analysis.violations,
      ...input.wholeProject.violations,
    ]) {
      if (violation.source.isWholeProject) {
        files[violation.file] ??= ResultFile(
          path: violation.file,
          status: FileStatus.judged,
          changed: scope.isChanged(violation.file),
        );
      }
    }
    return files;
  }

  final List<ResultFile> files;
  final List<CompileError> compileErrors;
  final List<ResultViolation> violations;
  final List<ResultViolation> hiddenViolations;
  final List<ResultSuppression> suppressions;
  final _Scope _scope;

  /// Whether [file] is one the gate judges: a blocking violation in it, or
  /// that it does not compile, fails the gate. It is a changed file on a
  /// change, and any file in the project judgement.
  bool isInScope(String file) => _scope.holds(file);
}

/// What the gate judges of an input: the changed files on a change, every
/// file in the project judgement.
final class _Scope {
  _Scope(GateInput input)
    : _ofAChange = input.scope == ResultScope.changed,
      _changedFiles = input.changedFiles;

  final bool _ofAChange;
  final Set<String> _changedFiles;

  /// Whether [file] is a changed file of a judgement on a change.
  bool isChanged(String file) => _ofAChange && _changedFiles.contains(file);

  /// Whether a blocking violation or a compile error in [file] fails the
  /// gate: in a changed file on a change, anywhere in the project
  /// judgement.
  bool holds(String file) => !_ofAChange || isChanged(file);
}
