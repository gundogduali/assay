import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/baseline/baseline_run.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/gate/consulted_baseline.dart';
import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:assay_cli/src/gate/gate_input.dart';
import 'package:assay_cli/src/gate/gate_reports.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/result.dart';

/// A run of the gate that has started and not ended yet: the project it
/// judges, the baseline file of that project, and the time since it
/// started.
final class OpenGateRun {
  /// Starts a run of the gate on [project]. Nothing is read yet.
  OpenGateRun(this.project)
    : _total = Stopwatch()..start(),
      baselineFile = BaselineFile(project.root);

  /// The project the run judges.
  final Project project;

  /// The baseline file of [project].
  final BaselineFile baselineFile;

  final Stopwatch _total;

  /// Consults [baseline], which [baselineFile] holds, for a run that
  /// [judged] the files of [analysis] in [project]: the entries that no
  /// longer match are removed from the file, and what the baseline holds
  /// now and did not hold at [grownSince] is how it grew.
  ConsultedBaseline consulted(
    Baseline baseline,
    BothEnginesRun judged,
    AssayResult analysis, {
    required BaselineBefore? grownSince,
  }) => ConsultedBaseline.of(
    baselineFile,
    baseline,
    judged.forTheBaseline(
      analysis,
      goneFiles: filesGoneFrom(project, baseline),
    ),
    grownSince: grownSince,
  );

  /// Whether [configuration], the configuration of [project], is in error
  /// because the packages of the project are not fetched: an options file
  /// it includes cannot be read, or cannot be compared with the preset it
  /// is the development variant of, and the project has no package
  /// `assay_lints`, which holds the presets, among its packages. That is
  /// so where the project has no package configuration, as after `flutter
  /// clean` and in a fresh checkout, and where the package configuration
  /// is older than the adoption of the preset.
  bool packagesNotFetched(Configuration configuration) =>
      configuration.errors.any(
        (error) => _whereAPackageIsMissing.contains(error.kind),
      ) &&
      project.pathOf(Preset.core.address) == null;

  /// The configuration errors a package that cannot be resolved leads to.
  static const Set<ConfigurationErrorKind> _whereAPackageIsMissing = {
    ConfigurationErrorKind.invalidInclude,
    ConfigurationErrorKind.presetNotComparable,
  };

  /// Decides the gate for [input], which holds what [judged] found.
  /// [consulted] is what the run made of the baseline, or `null` when it
  /// consulted none: the result says the state of the baseline with it.
  GateRun decided(
    BothEnginesRun judged,
    GateInput input, {
    ConsultedBaseline? consulted,
  }) {
    final watch = Stopwatch()..start();
    final decided = decideGate(input);
    final outcome = consulted == null
        ? decided
        : GateOutcome(
            result: decided.result.withBaseline(consulted.state),
            delivered: decided.delivered,
          );
    return GateRun(
      outcome: outcome,
      timings: GateTimings(
        ownEngine: judged.ownEngine,
        crossFilePass: judged.wholeProject?.took,
        secondEngine: judged.second?.duration ?? Duration.zero,
        merge: watch.elapsed,
        total: _total.elapsed,
      ),
      baselineFailure: consulted?.failure,
    );
  }

  /// Writes the full report of [decided], a run the gate has decided, and
  /// gives the run as it ends: with [notes] and [warnings] as what a person
  /// is told besides its result, and with what went wrong when the report
  /// could not be written. The report closes with the notes and the
  /// timings.
  GateRun reported(
    GateRun decided, {
    List<String> notes = const [],
    List<String> warnings = const [],
  }) {
    final outcome = decided.outcome;
    String? reportFailure;
    try {
      GateReports(project.root).write(
        outcome,
        closing: [
          for (final note in notes)
            ...ConsoleStyle.plain.wrapped(note, first: ''),
          decided.timings.text,
          '',
        ].join('\n'),
      );
    } on FileSystemException catch (exception) {
      reportFailure =
          'assay could not write the full report to `${outcome.reportPath}`: '
          '${fileErrorText(exception)}.';
    }
    return GateRun(
      outcome: outcome,
      timings: decided.timings,
      notes: notes,
      warnings: warnings,
      reportFailure: reportFailure,
      baselineFailure: decided.baselineFailure,
    );
  }
}
