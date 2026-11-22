import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/gate/delivered_record.dart';
import 'package:assay_cli/src/gate/gate_message.dart';
import 'package:assay_cli/src/gate/gate_message_parts.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:meta/meta.dart';

/// What the baseline says about a judgement of the gate.
@immutable
final class GateBaseline {
  /// Creates the state of a baseline. Its lists are kept in the order given.
  GateBaseline({
    Iterable<Fingerprint> known = const [],
    Iterable<BaselineGrowthEntry> growth = const [],
    Iterable<BaselineGrowthRecord> growthRecords = const [],
  }) : known = Set.unmodifiable(known),
       growth = List.unmodifiable(growth),
       growthRecords = List.unmodifiable(growthRecords);

  /// The fingerprints of the violations of the judgement that the baseline
  /// knows.
  final Set<Fingerprint> known;

  /// The entries that are in the baseline now and were not before the
  /// change under judgement. They fail the gate at turn end. In the
  /// project judgement, which judges no change, they are the entries that
  /// were not in the baseline at the commit before the one that is checked
  /// out, and are reported only.
  final List<BaselineGrowthEntry> growth;

  /// The growth records that [growth] belongs to.
  final List<BaselineGrowthRecord> growthRecords;
}

/// The whole-project results of a judgement at turn end: what a pass over
/// the whole project found, also in files the change did not touch.
/// They are reported and never fail the gate.
@immutable
final class WholeProjectResults {
  /// Creates the whole-project results. Its lists are kept in the order
  /// given.
  WholeProjectResults({
    Iterable<ResultViolation> violations = const [],
    Iterable<CompileError> compileErrors = const [],
  }) : violations = List.unmodifiable(violations),
       compileErrors = List.unmodifiable(compileErrors);

  /// No whole-project result.
  static final WholeProjectResults none = WholeProjectResults();

  /// The results of the cross-file checks, without those the baseline
  /// knows.
  final List<ResultViolation> violations;

  /// The compile errors in files the change did not touch.
  final List<CompileError> compileErrors;
}

/// Everything a decision of the gate is made from.
@immutable
final class GateInput {
  /// Creates the input of one decision.
  ///
  /// [scope] is [ResultScope.changed] for the judgement at turn end and
  /// [ResultScope.project] for the project judgement; the gate judges no
  /// given paths, so [ResultScope.paths] is an [ArgumentError].
  GateInput({
    required this.scope,
    required this.analysis,
    required this.reportPath,
    Iterable<String> changedFiles = const [],
    Iterable<NewSuppression> newSuppressions = const [],
    Iterable<ConfigurationChange> configurationChanges = const [],
    this.baseline,
    WholeProjectResults? wholeProject,
    Iterable<ResultConfigurationError> configurationErrors = const [],
    this.packagesNotFetched = false,
    DeliveredRecord? delivered,
  }) : changedFiles = Set.unmodifiable(changedFiles),
       newSuppressions = List.unmodifiable(newSuppressions),
       configurationChanges = List.unmodifiable(configurationChanges),
       wholeProject = wholeProject ?? WholeProjectResults.none,
       configurationErrors = List.unmodifiable(configurationErrors),
       delivered = delivered ?? DeliveredRecord.empty {
    if (scope == ResultScope.paths) {
      throw ArgumentError.value(
        scope,
        'scope',
        'The gate judges the changed files or the project.',
      );
    }
  }

  /// What the gate judges: the changed files, at turn end, or the project.
  final ResultScope scope;

  /// The merged analysis result: the files with their status, the compile
  /// errors, and the violations of assay's engine and of the standard
  /// analysis command together, with the configuration they were found
  /// under. Its command, its scope and its verdict are not read.
  ///
  /// It need not be tidy. A compile error that both engines reported counts
  /// once; a file with a compile error is not judged whatever its status
  /// says, and the violations in it are dropped; and at turn end whatever
  /// is in a file that is not a changed file is left out.
  final AssayResult analysis;

  /// The path the full report is written to, relative to the project root,
  /// with forward slashes. The decision names it and writes nothing.
  final String reportPath;

  /// The changed files of the change under judgement, each by its path
  /// relative to the project root, with forward slashes. Not read in the
  /// project judgement.
  final Set<String> changedFiles;

  /// The suppressions the change added.
  final List<NewSuppression> newSuppressions;

  /// The changes the change made to the configuration.
  final List<ConfigurationChange> configurationChanges;

  /// What the baseline says, or `null` when no baseline was consulted.
  final GateBaseline? baseline;

  /// The whole-project results.
  final WholeProjectResults wholeProject;

  /// The configuration errors that something else than the analysis found,
  /// such as a baseline file that cannot be read. Those of the
  /// configuration of [analysis] count as well.
  final List<ResultConfigurationError> configurationErrors;

  /// Whether the configuration is in error because the packages of the
  /// project are not fetched: the package that holds the presets cannot be
  /// resolved, so the preset the project adopts cannot be read. The message
  /// then says to fetch them, where it would say to correct the
  /// configuration; the gate fails on the configuration error all the same.
  final bool packagesNotFetched;

  /// The session's record of what earlier gate runs delivered.
  final DeliveredRecord delivered;
}

/// What a decision of the gate gives.
@immutable
final class GateOutcome {
  /// Creates an outcome.
  const GateOutcome({required this.result, required this.delivered});

  /// The result of the gate: the verdict and the ways in which it fails,
  /// with everything that was judged, the message and the path of the full
  /// report.
  final AssayResult result;

  /// The session's record of what was delivered, with what [message]
  /// covers added: what the caller stores for the next gate run of the
  /// session.
  final DeliveredRecord delivered;

  /// What the gate tells an agent, and whether there is anything to hand
  /// over.
  GateMessage get message => _gate.message;

  /// The path the full report is to be written to, relative to the project
  /// root, with forward slashes: the one the message names.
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
/// At turn end ([ResultScope.changed]) the gate fails on a blocking
/// violation in a changed file, on a changed file that does not compile, on
/// baseline growth and on a configuration error. The baseline does not
/// apply to a changed file, and nothing in any other file fails
/// the gate.
///
/// In the project judgement ([ResultScope.project]) it fails on a blocking
/// violation that the baseline does not know, on a file that does not
/// compile and on a configuration error.
///
/// Advisory violations, new suppressions, configuration changes and
/// whole-project results never fail it.
GateOutcome decideGate(GateInput input) {
  final judged = _Judged.of(input);
  final parts = _partsOf(input, judged);
  final (:message, :delivered) = composeGateMessage(parts, input.delivered);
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
        configurationChanges: input.configurationChanges,
        message: message,
        reportPath: input.reportPath,
      ),
    ),
    delivered: delivered,
  );
}

/// What the gate decides for [input], whose analysis [judged] holds tidied,
/// as the message is composed from it: the ways in which the gate fails,
/// with everything they were decided from.
GateMessageParts _partsOf(GateInput input, _Judged judged) {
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
  return GateMessageParts(
    scope: input.scope,
    failedBecause: [
      ..._failuresOf(input, judged, inBaseline),
      if (configurationErrors.isNotEmpty) FailureReason.configurationError,
    ],
    configurationErrors: configurationErrors,
    packagesNotFetched: input.packagesNotFetched,
    files: judged.files,
    compileErrors: judged.compileErrors,
    violations: judged.violations,
    inBaseline: inBaseline,
    baselineGrowth: growth,
    growthRecords: baseline?.growthRecords ?? const <BaselineGrowthRecord>[],
    newSuppressions: input.newSuppressions,
    configurationChanges: input.configurationChanges,
    reportPath: input.reportPath,
  );
}

/// The ways in which the gate fails for [input] by what was judged: a
/// blocking violation, a file that does not compile, and at turn end what
/// the change added to the baseline. [inBaseline] holds the fingerprints of
/// the violations the baseline knows, which fail nothing in the project
/// judgement.
List<FailureReason> _failuresOf(
  GateInput input,
  _Judged judged,
  Set<Fingerprint> inBaseline,
) {
  final atTurnEnd = input.scope == ResultScope.changed;
  bool fails(ResultViolation violation) =>
      violation.tier == Tier.blocking &&
      violation.source != ViolationSource.crossFile &&
      (atTurnEnd || !inBaseline.contains(violation.fingerprint));

  return [
    if (judged.violations.any(fails)) FailureReason.blockingViolation,
    if (judged.files.any(
      (file) =>
          file.status == FileStatus.notJudged && judged.isInScope(file.path),
    ))
      FailureReason.compileError,
    if (atTurnEnd && (input.baseline?.growth.isNotEmpty ?? false))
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
        violation.source == ViolationSource.crossFile ||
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
  /// not judged, and every file a result of a cross-file check is in.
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
    // A result of a cross-file check can be in a file that nothing else
    // named.
    for (final violation in [
      ...input.analysis.violations,
      ...input.wholeProject.violations,
    ]) {
      if (violation.source == ViolationSource.crossFile) {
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
  /// that it does not compile, fails the gate. It is a changed file at turn
  /// end, and any file in the project judgement.
  bool isInScope(String file) => _scope.holds(file);
}

/// What the gate judges of an input: the changed files at turn end, every
/// file in the project judgement.
final class _Scope {
  _Scope(GateInput input)
    : _atTurnEnd = input.scope == ResultScope.changed,
      _changedFiles = input.changedFiles;

  final bool _atTurnEnd;
  final Set<String> _changedFiles;

  /// Whether [file] is a changed file of a judgement at turn end.
  bool isChanged(String file) => _atTurnEnd && _changedFiles.contains(file);

  /// Whether a blocking violation or a compile error in [file] fails the
  /// gate: in a changed file at turn end, anywhere in the project
  /// judgement.
  bool holds(String file) => !_atTurnEnd || isChanged(file);
}
