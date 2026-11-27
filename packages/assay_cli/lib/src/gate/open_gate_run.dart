import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/baseline/baseline_run.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/engine/engine.dart' as engine;
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/consulted_baseline.dart';
import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:assay_cli/src/gate/gate_input.dart';
import 'package:assay_cli/src/gate/gate_reports.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:assay_cli/src/result/result.dart';

/// A run of the gate that has started and not ended yet: the project it
/// judges, the baseline file of that project, and the time since it
/// started.
final class OpenGateRun {
  /// Starts a run of the gate on [project]. Nothing is read yet.
  ///
  /// [fullReport] is the path the full report is written to, absolute or
  /// relative to the project root, where the caller chose one. [git] is how
  /// git is run.
  OpenGateRun(this.project, {required this.git, String? fullReport})
    : _total = Stopwatch()..start(),
      baselineFile = BaselineFile(project.root),
      _fullReport = fullReport == null ? null : _named(project, fullReport);

  /// The project the run judges.
  final Project project;

  /// How the run runs git.
  final GitProgram git;

  /// The path of the full report that the caller chose, as a result names
  /// it, or `null` where the gate writes it to its own path.
  final String? _fullReport;

  /// [path], absolute or relative to the root of [project], as a result
  /// names the full report: relative to the project root with forward
  /// slashes where it is inside the project, and absolute where it is not.
  static String _named(Project project, String path) {
    final absolute = project.absolutePath(path);
    return project.contains(absolute)
        ? project.relativePath(absolute)
        : absolute;
  }

  /// The path the full report of the run is written to: the one the
  /// caller chose, and else [ownPath], the gate's own path for the run.
  String reportPathOr(String ownPath) => _fullReport ?? ownPath;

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

  /// What the project judgement makes of [baseline], which the baseline
  /// file of [project] holds, for the run [judged] of both engines and its
  /// merged [analysis]: none where there is no baseline or the engines did
  /// not run, and else its growth is counted since the commit before the
  /// one that is checked out.
  ConsultedBaseline? consultedInTheProject(
    Baseline? baseline,
    BothEnginesRun judged,
    AssayResult analysis,
  ) => baseline == null || !judged.ran
      ? null
      : consulted(
          baseline,
          judged,
          analysis,
          grownSince: baselineAtThePreviousCommit(project, git: git),
        );

  /// What the judgement of [changes] makes of [baseline], for the run
  /// [engines] of both engines and its merged [analysis]: none where there
  /// is no baseline, and none under a configuration in error, where there
  /// are no changes; and else its growth is counted since the baseline
  /// before the change.
  ConsultedBaseline? consultedOnChange(
    Baseline? baseline,
    ChangeUnderJudgement? changes,
    BothEnginesRun engines,
    AssayResult analysis,
  ) => changes == null || baseline == null
      ? null
      : consulted(
          baseline,
          engines,
          analysis,
          grownSince: (before: changes.source.baselineBefore(), commit: null),
        );

  /// Whether [configuration], the configuration of [project], is in error
  /// because the packages of the project are not fetched (see
  /// [packagesNotFetched] of the engine).
  bool packagesNotFetched(Configuration configuration) =>
      engine.packagesNotFetched(project, configuration);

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
        : GateOutcome(result: decided.result.withBaseline(consulted.state));
    return GateRun(
      outcome: outcome,
      timings: GateTimings(
        ownEngine: judged.ownEngine,
        crossFilePass: judged.wholeProject?.crossFile?.took,
        projectFileChecks: judged.wholeProject?.projectFiles?.took,
        secondEngine: judged.second?.duration ?? Duration.zero,
        merge: watch.elapsed,
        total: _total.elapsed,
      ),
      baselineFailure: consulted?.failure,
    );
  }

  /// Writes the full report of [decided], a run the gate has decided, and
  /// gives the run as it ends: with [facts] as what the run says of itself
  /// in its result, its notes and warnings among them as what a person is
  /// told besides the result, and with what went wrong when the report
  /// could not be written. The report closes with the notes and the
  /// timings.
  ///
  /// A baseline file or a full report that could not be written is a
  /// warning of the result as well: the run still judged, and a caller
  /// that reads the result learns of it there, although the command ends
  /// as one that could not run.
  GateRun reported(GateRun decided, GateRunFacts facts) {
    final baselineFailure = decided.baselineFailure;
    final outcome = _withFacts(
      decided.outcome,
      facts.warning([?baselineFailure]),
    );
    final GateRunFacts(:notes, :warnings) = facts;
    String? reportFailure;
    try {
      GateReports(project.root).write(
        outcome,
        anywhere: _fullReport != null,
        closing: [
          for (final note in notes)
            ...const ConsolePage(ConsoleStyle.plain).lines([Span(note)]),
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
      outcome: reportFailure == null
          ? outcome
          : _withFacts(
              decided.outcome,
              facts.warning([?baselineFailure, reportFailure]),
            ),
      timings: decided.timings,
      notes: notes,
      warnings: warnings,
      reportFailure: reportFailure,
      baselineFailure: baselineFailure,
    );
  }

  /// [outcome] with [facts] as what the run says of itself in its result.
  static GateOutcome _withFacts(GateOutcome outcome, GateRunFacts facts) {
    final result = outcome.result;
    final gate = result.gate;
    if (gate == null) return outcome;
    return GateOutcome(result: result.withGate(gate.withRun(facts)));
  }
}
