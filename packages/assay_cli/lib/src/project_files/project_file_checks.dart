import 'dart:math';

import 'package:analyzer/source/line_info.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/project_files/app_backup_allowed.dart';
import 'package:assay_cli/src/project_files/cleartext_traffic_allowed.dart';
import 'package:assay_cli/src/project_files/debuggable_app.dart';
import 'package:assay_cli/src/project_files/exported_component_without_permission.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:assay_cli/src/project_files/secret_in_shipped_file.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/result/cross_file_report.dart';
import 'package:assay_cli/src/result/project_file_report.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/result/verdict.dart';

/// The project-file checks, in the order of the checks: the secrets of the
/// shipped files first, then the four settings of the platform files.
const List<ProjectFileAnalysis> projectFileAnalyses = [
  SecretInShippedFile(),
  CleartextTrafficAllowed(),
  DebuggableApp(),
  AppBackupAllowed(),
  ExportedComponentWithoutPermission(),
];

/// A run of the project-file checks on the project: each check that is on,
/// over the files it asks the facts of the run for, each read once.
///
/// Every result is a violation with the source `project_file`, the check's
/// name as its rule, the advisory tier, the security class of the check
/// and a fingerprint of the check's name, the file and what the result is
/// in it: its place and the text of its range, the attribute or the value
/// as it is written, never the line around it; the empty text for a result
/// of a whole file. An edit of other text on its line keeps it the result
/// it was, and a result whose own text or place changed is another. No
/// result is placed in a path that `assay.exclude` or `analyzer.exclude`
/// covers, nor in one that the check's own `exclude` covers. The files of
/// the result are the files the checks read and judged, in no excluded
/// path; a file they read and could not judge is named apart, with why.
///
/// A check that throws ends nothing: it is reported as failed, with what
/// it threw, and the other checks run all the same. The checks are
/// advisory: only a configuration error, under which nothing runs, fails
/// the run.
final class ProjectFileChecks {
  /// Creates the run of [analyses], which are the checks that exist unless
  /// given, through [engine], which names the configuration in the result.
  const ProjectFileChecks(this.engine, {this.analyses = projectFileAnalyses});

  /// The name of the command the run is made for, as a result carries it.
  static const command = 'project-files';

  /// The engine whose rules the configuration is read against.
  final Engine engine;

  /// The checks that can run.
  final List<ProjectFileAnalysis> analyses;

  /// The names of the checks that can run, in their order.
  List<String> get names => [
    for (final analysis in analyses) analysis.check.key,
  ];

  /// Runs the checks named [only] on [project] under [configuration], or
  /// every check when [only] is empty. A check that the configuration
  /// switches off does not run, named or not. On a change, [touched] says
  /// whether it touched the file at a path, and a check that judges each
  /// of its files apart reads only those the change touched (see
  /// [ProjectFileFacts.judgesAlone]); without it the run is on the project
  /// as it is.
  ///
  /// When [configuration] is in error nothing runs: the result names the
  /// configuration errors, holds no file and fails.
  Future<AssayResult> run(
    Project project,
    Configuration configuration, {
    Set<String> only = const {},
    bool Function(String path)? touched,
  }) async {
    final clock = Stopwatch()..start();
    final named = engine.configurationOf(project, configuration);
    if (named.errors.isEmpty) {
      final checks = _Checks(project, configuration, touched);
      for (final analysis in analyses) {
        if (only.isEmpty || only.contains(analysis.check.key)) {
          checks.runOf(analysis);
        }
      }
      return checks.resultUnder(named, took: clock.elapsed);
    }
    return AssayResult.ofNoFile(
      command: command,
      scope: ResultScope.project,
      configuration: named,
      projectFiles: ProjectFileReport(
        checks: const [],
        filesRead: 0,
        took: clock.elapsed,
      ),
    );
  }
}

/// The checks of one run while they run: what became of each, and what
/// they found where a result may be placed.
final class _Checks {
  _Checks(
    this._project,
    this._configuration,
    bool Function(String path)? touched,
  ) : _facts = ProjectFileFacts(_project, touched: touched),
      _excluded = _project.exclusionsOf(_configuration);

  final Project _project;
  final Configuration _configuration;
  final ProjectFileFacts _facts;
  final Exclusions _excluded;

  final _became = <CrossFileCheckOutcome>[];
  final _kept = <(ProjectFileCheck, ProjectFileFinding)>[];

  /// Runs [analysis] unless the configuration switches it off, and keeps
  /// what it found where a result may be placed, or that it failed.
  void runOf(ProjectFileAnalysis analysis) {
    final check = analysis.check;
    final configured = _configuration.projectFileCheck(check);
    if (!configured.enabled.value) {
      _became.add(CrossFileCheckOutcome(check.key, CrossFileCheckStatus.off));
      return;
    }
    try {
      final found = analysis.findingsIn(_facts, configured.parameters);
      _kept.addAll([
        for (final finding in found)
          if (_mayHold(check, finding.path)) (check, finding),
      ]);
      _became.add(CrossFileCheckOutcome(check.key, CrossFileCheckStatus.ran));
    } on Object catch (error) {
      _became.add(_brokenBy(check, error));
    }
  }

  /// What became of [check], which threw [error].
  static CrossFileCheckOutcome _brokenBy(ProjectFileCheck check, Object error) {
    final what = switch (firstLineOf('$error')) {
      '' => '${error.runtimeType}',
      final line => line,
    };
    return CrossFileCheckOutcome(
      check.key,
      CrossFileCheckStatus.failed,
      failure:
          'The check failed with `$what`. That is a defect of the check, not '
          'of the project.',
    );
  }

  /// Whether a result of [check] may be placed in the file at [path]: in
  /// no excluded path, and in none that the check's own `exclude` covers.
  bool _mayHold(ProjectFileCheck check, String path) {
    final absolute = _project.absolutePath(path);
    return !_excluded.excludesFile(absolute) &&
        !_excluded.excludesFileForProjectFileCheck(check, absolute);
  }

  /// The result of the run, made under [configuration], with [took] as the
  /// time the run took.
  AssayResult resultUnder(
    ResultConfiguration configuration, {
    required Duration took,
  }) {
    final read = _facts.filesRead;
    final why = {
      for (final MapEntry(key: path, value: sentence)
          in _facts.whyNotChecked.entries)
        if (!_excluded.excludesFile(_project.absolutePath(path)))
          path: sentence,
    };
    return AssayResult(
      command: ProjectFileChecks.command,
      scope: ResultScope.project,
      configuration: configuration,
      files: [
        for (final path in read)
          if (!_facts.whyNotChecked.containsKey(path) &&
              !_excluded.excludesFile(_project.absolutePath(path)))
            ResultFile(path: path, status: FileStatus.judged),
      ],
      compileErrors: const [],
      violations: _violations(),
      hiddenViolations: const [],
      suppressions: const [],
      projectFiles: ProjectFileReport(
        checks: _became,
        filesRead: read.length,
        took: took,
        notChecked: why.keys,
        whyNotChecked: why.values,
        setAside: _facts.setAside,
        judgedNoFile: _facts.checksThatJudgedNoFile,
      ),
    );
  }

  /// What the checks found, as violations in the order of their files, by
  /// place and check in each.
  List<ResultViolation> _violations() {
    final ordered = [..._kept]..sort(_byPlace);
    final fingerprints = fingerprintsOf([
      for (final (check, finding) in ordered)
        (rule: check.key, file: finding.path, line: _identityOf(finding)),
    ]);
    return [
      for (final (index, (check, finding)) in ordered.indexed)
        ResultViolation(
          rule: check.key,
          source: ViolationSource.projectFile,
          tier: Tier.advisory,
          file: finding.path,
          range: finding.range,
          message: finding.message,
          howToFix: finding.howToFix,
          fingerprint: fingerprints[index],
          security: check.security,
          ofTheWholeFile: finding.ofTheWholeFile,
        ),
    ];
  }

  static int _byPlace(
    (ProjectFileCheck, ProjectFileFinding) left,
    (ProjectFileCheck, ProjectFileFinding) right,
  ) {
    final (leftCheck, leftFinding) = left;
    final (rightCheck, rightFinding) = right;
    final byFile = leftFinding.path.compareTo(rightFinding.path);
    if (byFile != 0) return byFile;
    final byRange = compareRanges(leftFinding.range, rightFinding.range);
    return byRange != 0 ? byRange : leftCheck.index - rightCheck.index;
  }

  /// What tells [finding] apart from the other results of its check in its
  /// file, as its fingerprint is made of it in place of the text of a
  /// line: its place and the text of its range, as the file writes it; the
  /// empty text for a result of a whole file.
  String _identityOf(ProjectFileFinding finding) {
    if (finding.ofTheWholeFile) return '';
    final text = _facts.textOf(finding.path) ?? '';
    final lines = _lines[finding.path] ??= LineInfo.fromContent(text);
    final range = finding.range;
    final start = _offsetOf(text, lines, range.startLine, range.startColumn);
    final end = _offsetOf(text, lines, range.endLine, range.endColumn);
    return '${finding.place} ${text.substring(start, max(start, end))}';
  }

  /// The offset in [text], whose lines start where [lines] say, of the
  /// one-based [column] of the one-based [line], within the text.
  static int _offsetOf(String text, LineInfo lines, int line, int column) {
    if (line < 1) return 0;
    if (line > lines.lineCount) return text.length;
    return min(lines.getOffsetOfLine(line - 1) + column - 1, text.length);
  }

  /// The lines of each file a result at a line is placed in.
  final _lines = <String, LineInfo>{};
}
