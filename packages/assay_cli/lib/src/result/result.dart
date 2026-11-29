import 'package:assay/assay.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/result/asset_report.dart';
import 'package:assay_cli/src/result/checks_run.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/metric_report.dart';
import 'package:assay_cli/src/result/project_file_report.dart';
import 'package:assay_cli/src/result/result_baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:meta/meta.dart';

/// What one judgement found: the one in-memory result that every reporter is
/// a projection of.
@immutable
final class AssayResult {
  /// Creates a result. Its lists are kept in the order given.
  AssayResult({
    required this.command,
    required this.scope,
    required this.configuration,
    required Iterable<ResultFile> files,
    required Iterable<CompileError> compileErrors,
    required Iterable<ResultViolation> violations,
    required Iterable<ResultViolation> hiddenViolations,
    required Iterable<ResultSuppression> suppressions,
    this.baseline,
    this.gate,
    this.metrics,
    this.crossFile,
    this.assets,
    this.projectFiles,
  }) : files = List.unmodifiable(files),
       compileErrors = List.unmodifiable(compileErrors),
       violations = List.unmodifiable(violations),
       hiddenViolations = List.unmodifiable(hiddenViolations),
       suppressions = List.unmodifiable(suppressions);

  /// Creates the result of a judgement that judged no file, such as one
  /// under a configuration in error: it holds no file and nothing that was
  /// found in one.
  AssayResult.ofNoFile({
    required String command,
    required ResultScope scope,
    required ResultConfiguration configuration,
    MetricReport? metrics,
    CrossFileReport? crossFile,
    AssetReport? assets,
    ProjectFileReport? projectFiles,
  }) : this(
         command: command,
         scope: scope,
         configuration: configuration,
         files: const [],
         compileErrors: const [],
         violations: const [],
         hiddenViolations: const [],
         suppressions: const [],
         metrics: metrics,
         crossFile: crossFile,
         assets: assets,
         projectFiles: projectFiles,
       );

  /// The name of the command that judged, such as `check`.
  final String command;

  /// What the judgement covers.
  final ResultScope scope;

  /// The configuration the judgement was made under.
  final ResultConfiguration configuration;

  /// Every file the judgement covers. A file in an excluded path is not
  /// among them.
  final List<ResultFile> files;

  /// The compile errors of the files that are not judged.
  final List<CompileError> compileErrors;

  /// The violations in the judged files.
  final List<ResultViolation> violations;

  /// The violations that a suppression hides. They are no part of
  /// [violations] and of no count; they are kept so that they can be reported
  /// on. The ordinal of a fingerprint counts among these and [violations]
  /// together, so no two violations of a file share a fingerprint.
  final List<ResultViolation> hiddenViolations;

  /// Every suppression in the judged files.
  final List<ResultSuppression> suppressions;

  /// What the baseline says of the result; `null` when no baseline was
  /// consulted: there is no baseline file, or the command was told to leave
  /// it aside.
  final ResultBaseline? baseline;

  /// What only the gate knows of the result; `null` for the result of any
  /// other command.
  final GateDetails? gate;

  /// The metric values of the project; `null` for any result but the
  /// metric report. The metric report judges nothing: it holds no
  /// violation, and nothing but a configuration error fails it.
  final MetricReport? metrics;

  /// What the run of the cross-file checks says of itself: the checks it
  /// ran and how long it took; `null` for any result but the one of
  /// `cross-file`. The cross-file checks are advisory: a file that does
  /// not compile does not fail them, and nothing but a configuration error
  /// does.
  final CrossFileReport? crossFile;

  /// What the run of the asset checks says of itself: the checks it ran,
  /// what it read and how long it took; `null` for any result but the one
  /// of `assets`. The asset checks report and never judge: nothing but a
  /// configuration error fails them.
  final AssetReport? assets;

  /// What the run of the project-file checks says of itself: the checks it
  /// ran, how many files they read and how long it took; `null` for any
  /// result but the one of `project-files`. The project-file checks are
  /// advisory: nothing but a configuration error fails them.
  final ProjectFileReport? projectFiles;

  /// What the run of whole-project checks says of itself, for the result
  /// of `cross-file`, of `assets` or of `project-files`; `null` for any
  /// other.
  ChecksRun? get checksRun => crossFile ?? assets ?? projectFiles;

  /// The fingerprints of the violations of the result that the baseline
  /// holds: the `known` ones. The gate says which they are itself.
  late final Set<Fingerprint> inBaseline =
      gate?.inBaseline ??
      {
        for (final violation in violations)
          if (baseline?.known.contains(violation.fingerprint) ?? false)
            violation.fingerprint,
      };

  /// Whether the baseline applies to [violation], one of [violations]: it
  /// does not to a violation of a rule on a change, where every violation
  /// in a changed file counts whatever the baseline holds. It applies to a
  /// whole-project result there as well, of a cross-file or a project-file
  /// check, which is in no changed file in particular.
  bool baselineAppliesTo(ResultViolation violation) =>
      scope != ResultScope.changed || violation.source.isWholeProject;

  /// What the baseline says of [violation], one of [violations], or `null`
  /// when the baseline does not apply to it: no baseline was consulted, or
  /// [baselineAppliesTo] says so.
  BaselineState? baselineStateOf(ResultViolation violation) {
    if (baseline == null || !baselineAppliesTo(violation)) return null;
    return inBaseline.contains(violation.fingerprint)
        ? BaselineState.known
        : BaselineState.notKnown;
  }

  /// Whether [violation], one of [violations], fails the judgement where
  /// the baseline does not let it pass: a violation of a blocking rule, and
  /// of an advisory one where the gate fails on advisory violations
  /// ([GateDetails.failsOnAdvisory]). A whole-project result, of a
  /// cross-file or a project-file check, never does.
  bool blocks(ResultViolation violation) =>
      violation.tier == Tier.blocking ||
      ((gate?.failsOnAdvisory ?? false) && !violation.source.isWholeProject);

  /// Whether the judgement fails by [file], one of [files] that is not
  /// judged: it does not on a change for a file that is not a changed
  /// file, where the gate fails by the changed files only.
  bool failsByNotJudged(ResultFile file) =>
      scope != ResultScope.changed || file.changed;

  /// Whether [recorded], one of [suppressions], is a new suppression: one
  /// that the change under judgement added. Only the gate on a change finds
  /// one, so it is `false` everywhere else.
  bool isNew(ResultSuppression recorded) =>
      _newSuppressions.contains(_placeOf(recorded.file, recorded.suppression));

  late final Set<(String, int, int)> _newSuppressions = {
    for (final added in gate?.newSuppressions ?? const <NewSuppression>[])
      _placeOf(added.file, added.suppression),
  };

  /// Where a suppression stands: no two of a result stand in one place.
  static (String, int, int) _placeOf(String file, Suppression suppression) =>
      (file, suppression.line, suppression.column);

  /// This result with what [baseline] says of it.
  AssayResult withBaseline(ResultBaseline baseline) => AssayResult(
    command: command,
    scope: scope,
    configuration: configuration,
    files: files,
    compileErrors: compileErrors,
    violations: violations,
    hiddenViolations: hiddenViolations,
    suppressions: suppressions,
    baseline: baseline,
    gate: gate,
    metrics: metrics,
    crossFile: crossFile,
    assets: assets,
    projectFiles: projectFiles,
  );

  /// This result with [gate] as what only the gate knows of it.
  AssayResult withGate(GateDetails gate) => AssayResult(
    command: command,
    scope: scope,
    configuration: configuration,
    files: files,
    compileErrors: compileErrors,
    violations: violations,
    hiddenViolations: hiddenViolations,
    suppressions: suppressions,
    baseline: baseline,
    gate: gate,
    metrics: metrics,
    crossFile: crossFile,
    assets: assets,
    projectFiles: projectFiles,
  );

  /// How many files were judged.
  int get filesJudged => _filesWith(FileStatus.judged);

  /// How many files are not judged because they do not compile.
  int get filesNotJudged => _filesWith(FileStatus.notJudged);

  /// How many violations of blocking rules there are.
  int get blocking => _violationsOf(Tier.blocking);

  /// How many violations of advisory rules there are.
  int get advisory => _violationsOf(Tier.advisory);

  /// The ways in which the judgement fails; empty when it passes.
  ///
  /// The gate decides them itself: it judges a change, or the project
  /// against a baseline, so not every blocking violation and not every file
  /// that does not compile fails it. The metric report judges nothing, and
  /// a file it could not measure does not fail it either; nor does a file
  /// that does not compile fail the cross-file checks, which are advisory,
  /// as the project-file checks are, and the asset checks judge nothing.
  List<FailureReason> get failedBecause {
    if (gate case final gate?) return gate.failedBecause;
    final judges = metrics == null && checksRun == null;
    return [
      if (judges &&
          violations.any(
            (violation) =>
                violation.tier == Tier.blocking &&
                !inBaseline.contains(violation.fingerprint),
          ))
        FailureReason.blockingViolation,
      if (judges && filesNotJudged > 0) FailureReason.compileError,
      if (configuration.errors.isNotEmpty) FailureReason.configurationError,
    ];
  }

  /// Whether the judgement passes. Outside the gate it fails on a blocking
  /// violation that the baseline does not hold, on a file that does not
  /// compile and on a configuration error.
  Verdict get verdict => failedBecause.isEmpty ? Verdict.pass : Verdict.fail;

  int _filesWith(FileStatus status) =>
      files.where((file) => file.status == status).length;

  int _violationsOf(Tier tier) =>
      violations.where((violation) => violation.tier == tier).length;
}
