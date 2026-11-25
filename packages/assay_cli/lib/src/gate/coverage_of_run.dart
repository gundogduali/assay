import 'package:assay/assay.dart';
import 'package:assay_cli/src/coverage/gate_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/gate_conditions.dart';
import 'package:assay_cli/src/gate/new_lines_of_change.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/condition_outcome.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:meta/meta.dart';

/// What a run of the gate makes of the coverage report it is given: the
/// line coverage, what became of each gate condition, and what a person is
/// told of the coverage besides.
///
/// The report is read when the run is made, before either engine runs, so
/// that a report that cannot be read ends the run before it has judged
/// anything; under a configuration in error none is read.
@immutable
final class CoverageOfRun {
  const CoverageOfRun._(this.coverage, this.conditions);

  /// The coverage of the project judgement of [project] under
  /// [configuration], by the report at [report], a path absolute or
  /// relative to the project root, or by none where [report] is `null`.
  ///
  /// Throws a `CoverageReportException` where the report cannot be read,
  /// is not lcov or names no file of the project.
  factory CoverageOfRun.ofProject(
    Project project,
    Configuration configuration,
    String? report,
  ) {
    final coverage = switch (_read(project, configuration, report)) {
      final read? => GateCoverage(read),
      null => null,
    };
    return CoverageOfRun._(
      coverage,
      judgeConditions(
        configuration.gateConditions,
        scope: ResultScope.project,
        coverage: coverage,
      ),
    );
  }

  /// The coverage of the judgement of [changes] in [project] under
  /// [configuration], with the new lines of the changed files it measures,
  /// by the report at [report] as for [CoverageOfRun.ofProject]. [changes]
  /// is `null` under a configuration in error, where no report is read.
  ///
  /// Throws a `CoverageReportException` as [CoverageOfRun.ofProject] does,
  /// and a `GitFailure` where git does not say what a file held.
  factory CoverageOfRun.ofChange(
    Project project,
    Configuration configuration,
    ChangeUnderJudgement? changes, {
    required String? report,
  }) {
    final coverage = switch ((changes, report)) {
      (final changes?, final report?) => switch (_read(
        project,
        configuration,
        report,
      )) {
        final read? => changes.coverageIn(project, read),
        null => null,
      },
      _ => null,
    };
    return CoverageOfRun._(
      coverage,
      judgeConditions(
        configuration.gateConditions,
        scope: ResultScope.changed,
        coverage: coverage,
      ),
    );
  }

  /// The coverage of [project] under [configuration] by the report at
  /// [report], or `null` where there is none and where the configuration
  /// is in error.
  static ProjectCoverage? _read(
    Project project,
    Configuration configuration,
    String? report,
  ) => report == null || configuration.errors.isNotEmpty
      ? null
      : ProjectCoverage.of(project, configuration, reportPath: report);

  /// The line coverage by the report, or `null` where none was read.
  final GateCoverage? coverage;

  /// What became of each gate condition the configuration writes.
  final List<ConditionOutcome> conditions;

  /// What a person is told of the line coverage besides what became of the
  /// conditions: the files under `lib/` that the report does not list,
  /// which count as not run; the stale files, of which the report says what
  /// they no longer hold; the files it lists that are no longer there; and
  /// the files it lists that are not measured. None where no report was
  /// read.
  List<String> get notes => switch (coverage) {
    null => const [],
    final coverage => [
      ?_unlistedNote(coverage.project),
      ?_staleNote(coverage.staleFiles),
      ?_goneNote(coverage.project.gone),
      ?_notMeasuredNote(coverage.project),
    ],
  };

  static String? _unlistedNote(ProjectCoverage project) {
    final unlisted = [
      for (final file in project.files)
        if (!file.inReport && file.coverable.isNotEmpty) file.path,
    ];
    if (unlisted.isEmpty) return null;
    final one = unlisted.length == 1;
    return 'Coverage: ${one ? '1 file under lib/ is' : '${unlisted.length} '
                  'files under lib/ are'} not in the coverage report, as no test '
        'loaded ${one ? 'it' : 'them'}, and ${one ? 'counts' : 'count'} as '
        'not run: ${namedFiles(unlisted)}.';
  }

  static String? _staleNote(List<String> stale) => stale.isEmpty
      ? null
      : 'Coverage: the coverage report is older than '
            '${ConsoleStyle.count(stale.length, 'file')} under lib/, changed '
            'since it was written: ${namedFiles(stale)}. A condition that '
            'counts such a file is not judged; write the report again after '
            'the last change.';

  static String? _goneNote(List<String> gone) => gone.isEmpty
      ? null
      : 'Coverage: the coverage report lists '
            '${gone.length == 1 ? '1 file of the project that is' : '${gone.length} files of the project that are'} '
            'no longer there, deleted or moved since it was written: '
            '${namedFiles(gone)}. A condition that would count such a file is '
            'not judged; write the report again after the last change.';

  static String? _notMeasuredNote(ProjectCoverage project) {
    final parts = [
      if (project.leftOut > 0)
        '${ConsoleStyle.count(project.leftOut, 'file')} of the project '
            'outside lib/ or in an excluded path, such as a test',
      if (project.outsideProject > 0)
        '${ConsoleStyle.count(project.outsideProject, 'file')} outside the '
            'project',
    ];
    return parts.isEmpty
        ? null
        : 'Coverage: the coverage report lists what is not measured: '
              '${parts.join(', and ')}.';
  }
}
