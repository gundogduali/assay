import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/changes/ledger_changed_files.dart';
import 'package:assay_cli/src/changes/new_suppressions.dart';
import 'package:assay_cli/src/changes/placed_suppression.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/gate/delivered_record.dart';
import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:assay_cli/src/gate/gate_reports.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';
import 'package:assay_cli/src/session/session_observation.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The gate, run on a project: what ties the two engines, the decision and
/// the full report together.
///
/// A run judges with both engines side by side: assay's own
/// engine for assay's rules, and the standard analysis command, called
/// once, for the SDK lints and the compile errors. It merges what the two
/// found, decides, and writes the full report under `.dart_tool/assay/`,
/// where the state of a session is kept as well. It edits no source file
/// and applies no fix.
///
/// A run that could not judge never passes. It throws the
/// [SecondEngineFailure] of a standard analysis command that could not be
/// run or did not end within its time limit, the [GitFailure] of a git that
/// did not say which files changed, and a [SessionStoreException] when the
/// state of a session cannot be read.
final class Gate {
  /// Creates the gate that judges with [rules] and with the second engine
  /// that [secondEngine] makes for them. [now] gives the moment a session
  /// is first observed at, which is the clock's unless given, and [git] is
  /// how git is run.
  Gate({
    required this.rules,
    required SecondEngine Function(RuleRegistry rules) secondEngine,
    this.now = DateTime.now,
    this.git = const GitProgram(),
  }) : _secondEngine = secondEngine;

  /// The name of the command a result of the gate names.
  static const command = 'gate';

  /// The rules of assay the gate judges with.
  final RuleRegistry rules;

  final SecondEngine Function(RuleRegistry rules) _secondEngine;

  /// The moment the gate takes for now.
  final DateTime Function() now;

  /// How the gate runs git.
  final GitProgram git;

  /// The project judgement: judges every file of [project] with both
  /// engines. It is the judgement of CI.
  Future<GateRun> judgeProject(Project project) async {
    final total = Stopwatch()..start();
    final configuration = project.readConfiguration(rules);
    final judged = await _judged(project, configuration);
    return _decided(
      project,
      judged,
      total,
      (analysis) => GateInput(
        scope: ResultScope.project,
        analysis: analysis,
        reportPath: GateReports.pathOf(scope: ResultScope.project),
        // No baseline is given: the gate does not consult the baseline
        // yet, so every blocking violation fails the project judgement,
        // also one that the baseline file of the project holds. What the
        // baseline says of the violations goes in here as `baseline`.
      ),
    );
  }

  /// The judgement at turn end: judges the changed files of [session] in
  /// [project] with both engines.
  ///
  /// The steps are those of the turn-end judgement. The configuration is
  /// loaded, and when it is in error the gate fails with the error as its
  /// message and judges nothing. The changed files are found, and of them
  /// the Dart files of the project that the configuration does not exclude
  /// are kept. The two engines run on those and what they found is merged.
  /// The new suppressions are found, by comparing the changed files with
  /// their before-state. Then the gate decides and writes the full report.
  /// With no changed file to judge the gate passes, and no engine is run.
  ///
  /// [session] is the identifier of the session whose change is judged.
  /// Without one it is the most recently observed session of the project.
  /// The session is observed here as by the hook after an edit: a session
  /// that is seen first by the gate is first observed now.
  ///
  /// [toAgent] says that the agent of the session is handed the message of
  /// this run, as it is at turn end. Only then is the session's record of
  /// what was delivered brought up to date. A run that a person starts by
  /// hand reads the record and leaves it as it is: it shows what the agent
  /// would be told and tells the agent nothing, so the next gate run at
  /// turn end still hands over what is new.
  ///
  /// Throws a [NoChangeToJudge] when nothing says what the change is.
  Future<GateRun> judgeChanges(
    Project project, {
    String? session,
    bool toAgent = false,
  }) async {
    final total = Stopwatch()..start();
    final store = SessionStore(project.root);
    final judgedSession = session ?? mostRecentlyObservedSession(project.root);
    final observation = judgedSession == null
        ? null
        : observeSession(
            projectRoot: project.root,
            session: judgedSession,
            now: now,
            git: git,
          );
    final configuration = project.readConfiguration(rules);
    final changes = configuration.errors.isEmpty
        ? _changesOf(project, configuration, judgedSession, observation)
        : null;
    final judged = await _judged(
      project,
      configuration,
      files: changes?.judged ?? const [],
    );
    final newSuppressions = changes == null
        ? const <NewSuppression>[]
        : _newSuppressionsOf(project, changes);
    final run = _decided(
      project,
      judged,
      total,
      (analysis) => GateInput(
        scope: ResultScope.changed,
        analysis: analysis,
        reportPath: GateReports.pathOf(
          scope: ResultScope.changed,
          session: judgedSession,
        ),
        changedFiles: changes?.judged ?? const [],
        newSuppressions: newSuppressions,
        // Two parts of the judgement at turn end are not found yet, and
        // each goes in here once it is. The changes the change made to the
        // configuration, as `configurationChanges`: the options file
        // against its before-state. And baseline growth, as `baseline`:
        // the baseline file against the before-state of the baseline. Both
        // before-states are answers of `changes.source`.
        delivered: judgedSession == null
            ? null
            : DeliveredRecord.of(store.read(judgedSession)),
      ),
      notes: [?changes?.note],
      warnings: [?changes?.warning],
    );
    if (toAgent && judgedSession != null) {
      store.update(judgedSession, run.outcome.delivered.storedIn);
    }
    return run;
  }

  /// The changed files of the change under judgement in [project], and
  /// which of them the gate judges under [configuration].
  ///
  /// They come from git where the project is in a repository: what differs
  /// from the session base of [session], which [observation] holds, and
  /// from the commit that is checked out where there is no session base.
  /// Where git has nothing to say about the project they come from the
  /// session ledger of [session].
  _Changes _changesOf(
    Project project,
    Configuration configuration,
    String? session,
    SessionObservation? observation,
  ) {
    final (:source, :from, :warning) = _sourceOf(project, session, observation);
    final changed = source.changedFiles();
    // What the gate keeps is what assay's engine judges: the store's own
    // files and whatever else is under `.dart_tool/` are never among them.
    final judgedHere = {
      for (final path in project.judgedFiles(configuration))
        project.relativePath(path),
    };
    return _Changes(
      source: source,
      from: from,
      warning: warning,
      changed: changed,
      judged: changed.where(judgedHere.contains).toList(),
    );
  }

  /// The new suppressions of [changes]: the suppressions in the changed
  /// files the gate judges that the before-state of their file does not
  /// hold.
  ///
  /// They are read from the text of each file, so also from one that does
  /// not compile. The before-state is asked only for a file that holds a
  /// suppression now: no other file can hold a new one.
  static List<NewSuppression> _newSuppressionsOf(
    Project project,
    _Changes changes,
  ) => [
    for (final file in changes.judged)
      if (placedSuppressionsOf(project.textOf(project.absolutePath(file)))
          case final now when now.isNotEmpty)
        ...newSuppressionsOf(
          file: file,
          now: now,
          before: changes.source.beforeStateOf(file),
        ),
  ];

  /// Where the changed files of [session] in [project] come from, in words
  /// as well, and what to warn of when it is not where they should.
  ({ChangedFilesSource source, String from, String? warning}) _sourceOf(
    Project project,
    String? session,
    SessionObservation? observation,
  ) {
    final sessionBase = observation?.base;
    final fromGit = GitChangedFiles.of(
      project.root,
      base: sessionBase,
      git: git,
    );
    if (fromGit != null) {
      final whose = session == null
          ? 'no session is known'
          : 'the session `$session` has no session base';
      return (
        source: fromGit,
        from: switch ((sessionBase, fromGit.base.commit)) {
          (_?, final commit?) =>
            'from git, compared with the session base ${_short(commit)} of '
                'the session `$session`',
          (_?, null) =>
            'from git, in a repository that had no commit when the session '
                '`$session` was first observed, so every file counts as '
                'changed',
          (null, final commit?) =>
            'from git, compared with the commit that is checked out, '
                '${_short(commit)}, as $whose',
          (null, null) =>
            'from git, in a repository with no commit, so every file counts '
                'as changed, as $whose',
        },
        warning: null,
      );
    }

    final repository = _repositoryAbove(project.root);
    if (session == null) {
      if (repository == null) {
        throw const NoChangeToJudge(
          'the project is in no git repository, and no session of an agent '
          'was observed in it',
        );
      }
      // Git would say what changed, and does not. Nothing else can.
      throw GitFailure(
        'The changed files cannot be read from git: there is a `.git` at '
        '`$repository`, but git has nothing to say about this project, and '
        'no session is known whose session ledger could say instead. '
        '$_seeWhy',
      );
    }
    final ledger = 'the session ledger of the session `$session`';
    return (
      source: LedgerChangedFiles.of(project.root, session: session),
      from: repository == null
          ? 'from $ledger, as the project is in no git repository'
          : 'from $ledger, as git has nothing to say about the project '
                'although there is a `.git` at `$repository`',
      warning: repository == null
          ? null
          : 'warning: there is a `.git` at `$repository`, but git has '
                'nothing to say about this project, so the changed files '
                'are taken from $ledger, which does not see a file that a '
                'shell command wrote. $_seeWhy',
    );
  }

  static const _seeWhy = 'Run `git status` in the project to see why.';

  /// The first characters of the name of [commit]: enough to tell it by.
  static String _short(String commit) =>
      commit.length <= 12 ? commit : commit.substring(0, 12);

  /// The `.git` of the repository the directory [root] looks to be in: the
  /// nearest one at or above it, or `null` when there is none. It says
  /// that git should know the project, also where git does not answer: it
  /// is not installed, it refuses a repository that another user owns, or
  /// the repository ignores the directory of the project.
  static String? _repositoryAbove(String root) {
    var directory = Directory(root).absolute;
    while (true) {
      final candidate = p.join(directory.path, '.git');
      if (FileSystemEntity.typeSync(candidate) !=
          FileSystemEntityType.notFound) {
        return candidate;
      }
      final parent = directory.parent;
      if (parent.path == directory.path) return null;
      directory = parent;
    }
  }

  /// Runs both engines on [project] under [configuration] and merges what
  /// they found: on the whole project, or on [files] only, each a path
  /// relative to the project root with forward slashes.
  ///
  /// No engine is run under a configuration in error, where nothing can be
  /// judged reliably, and none where [files] is empty: both engines take no
  /// file to mean the whole project.
  Future<_Judged> _judged(
    Project project,
    Configuration configuration, {
    List<String>? files,
  }) async {
    final engine = Engine(rules: rules);
    if (configuration.errors.isNotEmpty || (files != null && files.isEmpty)) {
      return _Judged(
        own: AssayResult(
          command: command,
          scope: ResultScope.project,
          configuration: engine.configurationOf(project, configuration),
          files: const [],
          compileErrors: const [],
          violations: const [],
          hiddenViolations: const [],
          suppressions: const [],
        ),
      );
    }

    // Side by side: the standard analysis command runs in a process of its
    // own while assay's engine judges in this one, so the wait is the
    // longer of the two.
    final started = _secondEngine(rules).judge(project, files: files);
    // A process of the operating system is started from the event loop and
    // not by the call that asks for it, and assay's engine keeps the loop
    // to itself for as long as it judges. The loop turns once here, so
    // that the command is running before the engine begins: without this
    // the command would start when the engine has ended, and the wait
    // would be the sum of the two.
    await Future<void>.delayed(Duration.zero);
    final watch = Stopwatch()..start();
    final own = await engine.judge(
      project,
      configuration,
      paths: [
        for (final file in files ?? const <String>[])
          project.absolutePath(file),
      ],
      command: command,
    );
    final ownEngine = watch.elapsed;
    final second = await started;
    return switch (second) {
      // Nothing is known of the files the command was run on.
      SecondEngineFailure() => throw second,
      SecondEngineResult() => _Judged(
        own: own,
        second: second,
        ownEngine: ownEngine,
      ),
    };
  }

  /// Decides the gate for what [judged] holds, with the input that [input]
  /// makes of the merged analysis result, and writes the full report.
  GateRun _decided(
    Project project,
    _Judged judged,
    Stopwatch total,
    GateInput Function(AssayResult analysis) input, {
    List<String> notes = const [],
    List<String> warnings = const [],
  }) {
    final watch = Stopwatch()..start();
    final outcome = decideGate(input(judged.merged()));
    final timings = GateTimings(
      ownEngine: judged.ownEngine,
      secondEngine: judged.second?.duration ?? Duration.zero,
      merge: watch.elapsed,
      total: total.elapsed,
    );
    String? reportFailure;
    try {
      GateReports(project.root).write(
        outcome,
        closing: [
          for (final note in notes)
            ...ConsoleStyle.plain.wrapped(note, first: ''),
          timings.text,
          '',
        ].join('\n'),
      );
    } on FileSystemException catch (exception) {
      final cause = exception.osError?.message ?? '';
      reportFailure =
          'assay could not write the full report to `${outcome.reportPath}`: '
          '${exception.message}${cause.isEmpty ? '' : ' ($cause)'}.';
    }
    return GateRun(
      outcome: outcome,
      timings: timings,
      notes: notes,
      warnings: warnings,
      reportFailure: reportFailure,
    );
  }
}

/// The changed files of one change under judgement, and where they came
/// from.
final class _Changes {
  _Changes({
    required this.source,
    required this.from,
    required this.warning,
    required this.changed,
    required this.judged,
  });

  /// Where the changed files came from, which also answers what a file and
  /// the baseline were before the change.
  final ChangedFilesSource source;

  /// [source] in words, as the middle of a sentence.
  final String from;

  /// What to warn the person of, or `null`: that the changed files do not
  /// come from git although the project looks to be in a repository.
  final String? warning;

  /// Every changed file, by its path relative to the project root.
  final List<String> changed;

  /// The changed files the gate judges: the Dart files of the project that
  /// the configuration does not exclude.
  final List<String> judged;

  /// What a person is told of the changed files: where they came from, how
  /// many there are and how many of them are judged.
  String get note {
    final count = changed.isEmpty
        ? 'None changed.'
        : '${changed.length} changed, ${judged.length} of them judged: the '
              'Dart files that the configuration does not exclude.';
    return 'Changed files: $from. $count';
  }
}

/// Nothing says what the change under judgement is, so the judgement at
/// turn end has nothing to judge. It is never taken for a change without a
/// changed file: that would pass.
@immutable
final class NoChangeToJudge implements Exception {
  /// Creates the exception; [why] says what is missing, as the end of a
  /// sentence.
  const NoChangeToJudge(this.why);

  /// What is missing.
  final String why;

  @override
  String toString() => why;
}

/// What the two engines found in one run of the gate.
final class _Judged {
  _Judged({required this.own, this.second, this.ownEngine = Duration.zero});

  /// What assay's own engine found, or the result of a judgement of no
  /// file.
  final AssayResult own;

  /// What the standard analysis command reported, or `null` when it was not
  /// run.
  final SecondEngineResult? second;

  /// How long assay's own engine took.
  final Duration ownEngine;

  /// The merged analysis result. The violations of assay's rules are those
  /// of assay's own engine, and what the second engine returns is added:
  /// it has dropped assay's rule names and what the command wrote twice.
  /// The violations are in the order of their files and in source order in
  /// each. A compile error that both engines report is in it twice; the
  /// decision counts it once.
  AssayResult merged() => AssayResult(
    command: own.command,
    scope: own.scope,
    configuration: own.configuration,
    files: own.files,
    compileErrors: [...own.compileErrors, ...?second?.compileErrors],
    violations: [...own.violations, ...?second?.violations]..sort(_compare),
    hiddenViolations: own.hiddenViolations,
    suppressions: own.suppressions,
  );

  static int _compare(ResultViolation a, ResultViolation b) {
    final byFile = a.file.compareTo(b.file);
    if (byFile != 0) return byFile;
    final byLine = a.range.startLine.compareTo(b.range.startLine);
    if (byLine != 0) return byLine;
    final byColumn = a.range.startColumn.compareTo(b.range.startColumn);
    return byColumn != 0 ? byColumn : a.rule.compareTo(b.rule);
  }
}

/// What one run of the gate gave.
@immutable
final class GateRun {
  /// Creates the record of a run.
  const GateRun({
    required this.outcome,
    required this.timings,
    this.notes = const [],
    this.warnings = const [],
    this.reportFailure,
  });

  /// What the gate decided: the result, the message and the path of the
  /// full report.
  final GateOutcome outcome;

  /// How long the parts of the run took.
  final GateTimings timings;

  /// What a person is told of the run besides its result, each a sentence
  /// or two of plain text: where the changed files came from. The full
  /// report closes with them and the timings.
  final List<String> notes;

  /// What the person is warned of, each one line for standard error. A
  /// warning changes no verdict.
  final List<String> warnings;

  /// What to tell the person when the full report could not be written, or
  /// `null` when it was written.
  final String? reportFailure;
}

/// The gate's own timings of one run: what the full report closes with, so
/// that the latency of the gate can be tracked.
@immutable
final class GateTimings {
  /// Creates the timings of a run.
  const GateTimings({
    required this.ownEngine,
    required this.secondEngine,
    required this.merge,
    required this.total,
  });

  /// How long assay's own engine took.
  final Duration ownEngine;

  /// How long the second engine took: the standard analysis command, from
  /// the call that starts it to the moment its report is read. The report
  /// is read when assay's own engine lets go of the event loop, so this is
  /// never much less than [ownEngine], however early the command ended.
  final Duration secondEngine;

  /// How long merging and deciding took.
  final Duration merge;

  /// How long the run took as a whole, up to the writing of the full
  /// report. The two engines run side by side, so it is about the longer
  /// of the two and not their sum.
  final Duration total;

  /// The timings in one line.
  String get text =>
      "Timings: assay's engine ${_seconds(ownEngine)} * standard analysis "
      'command ${_seconds(secondEngine)} * merge ${_seconds(merge)} * '
      'total ${_seconds(total)}';

  static String _seconds(Duration time) =>
      '${(time.inMilliseconds / Duration.millisecondsPerSecond).toStringAsFixed(1)} s';
}
