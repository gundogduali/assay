import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/baseline/baseline_matching.dart';
import 'package:assay_cli/src/baseline/baseline_run.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/changes/configuration_changes.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/changes/ledger_changed_files.dart';
import 'package:assay_cli/src/changes/new_suppressions.dart';
import 'package:assay_cli/src/changes/paths_on_disk.dart';
import 'package:assay_cli/src/changes/placed_suppression.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/gate/blocked_state.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/gate/delivered_record.dart';
import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:assay_cli/src/gate/gate_reports.dart';
import 'package:assay_cli/src/gate/person_notice.dart';
import 'package:assay_cli/src/gate/told_record.dart';
import 'package:assay_cli/src/ledger/configuration_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';
import 'package:assay_cli/src/session/hook_log.dart';
import 'package:assay_cli/src/session/session_observation.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The gate, run on a project: what ties the two engines, the decision and
/// the full report together.
///
/// A run judges with both engines side by side: assay's own
/// engine for assay's rules, and the standard analysis command for the
/// SDK lints and the compile errors. It merges what the two
/// found, decides, and writes the full report under `.dart_tool/assay/`,
/// where the state of a session is kept as well. It edits no source file
/// and applies no fix.
///
/// A run consults the baseline of a project that has a baseline file.
/// It removes the entries that no longer match as it runs: an
/// entry whose file it judged, with the engine responsible for the rule of
/// the entry, and found no violation for, and an entry whose file is gone.
/// The baseline file is the only file of the project the gate writes, and
/// it only removes from it. A baseline file that cannot be read is a
/// configuration error: nothing is judged, and the gate fails.
///
/// A run that fails while the standard analysis command runs stops that
/// command, with every process it started, before it ends.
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
  }) : _engines = BothEngines(rules: rules, secondEngine: secondEngine);

  /// The name of the command a result of the gate names.
  static const command = 'gate';

  /// The rules of assay the gate judges with.
  final RuleRegistry rules;

  final BothEngines _engines;

  /// The moment the gate takes for now.
  final DateTime Function() now;

  /// How the gate runs git.
  final GitProgram git;

  /// The project judgement: judges every file of [project] with both
  /// engines, against the baseline. It is the judgement of CI.
  ///
  /// A violation whose fingerprint is in the baseline is known and does
  /// not fail the gate; a blocking violation that is not in it does, and
  /// so does a file that does not compile, which is never in a baseline.
  ///
  /// The result says how the baseline grew, which fails nothing here. In a
  /// repository it is the entries that are in the baseline now and were
  /// not in the commit before the one that is checked out. Where there is
  /// no such commit to read, in a project in no repository, at the first
  /// commit and in a clone that holds no earlier one, it is the growth
  /// records of the baseline file.
  Future<GateRun> judgeProject(Project project) async {
    final total = Stopwatch()..start();
    final configuration = project.readConfiguration(rules);
    final file = BaselineFile(project.root);
    final (:baseline, :errors) = file.readOrError();
    final judged = await _engines.judge(
      project,
      configuration,
      command: command,
      otherConfigurationErrors: errors,
    );
    final analysis = judged.merged();
    final consulted = baseline == null || !judged.ran
        ? null
        : _consulted(
            project,
            file,
            baseline,
            judged,
            analysis,
            grownSince: _sinceThePreviousCommit(project),
          );
    return _decided(
      project,
      judged,
      total,
      GateInput(
        scope: ResultScope.project,
        analysis: analysis,
        reportPath: GateReports.pathOf(scope: ResultScope.project),
        packagesNotFetched: _packagesNotFetched(project, configuration),
        baseline: consulted?.forTheDecision,
      ),
      consulted: consulted,
    );
  }

  /// What the baseline of [project] was at the commit before the one that
  /// is checked out, with the name of that commit, or `null` where there
  /// is none to read: the project is in no repository, the commit that is
  /// checked out is the first one, a clone holds no earlier one, or git
  /// does not answer. The growth of the baseline is printed, and fails
  /// nothing in the project judgement, so neither does a git that fails.
  ({BeforeState before, String? commit})? _sinceThePreviousCommit(
    Project project,
  ) {
    try {
      final previous = GitChangedFiles.ofPreviousCommit(project.root, git: git);
      return previous == null
          ? null
          : (before: previous.baselineBefore(), commit: previous.base.commit);
    } on GitFailure {
      return null;
    }
  }

  /// Consults [baseline], which [file] holds, for a run that [judged] the
  /// files of [analysis] in [project].
  ///
  /// The entries that no longer match are removed from the file: [judged]
  /// speaks for the entry of a file it judged, and a file that is in the
  /// project no longer is gone. When the file cannot be written, nothing
  /// was removed, and the run says why.
  ///
  /// [grownSince] is what the baseline was before, and the commit it was
  /// read at where it was read at one. What the baseline holds now and did
  /// not hold then is how it grew. Where [grownSince] is `null`, and where
  /// it holds no baseline that can be read, it is not known how the
  /// baseline grew, and no entry counts as added.
  static _Consulted _consulted(
    Project project,
    BaselineFile file,
    Baseline baseline,
    BothEnginesRun judged,
    AssayResult analysis, {
    required ({BeforeState before, String? commit})? grownSince,
  }) {
    final match = matchBaseline(
      baseline,
      baselineRunOf(
        analysis,
        baseline: baseline,
        project: project,
        judgesRule: judged.judgesRule,
      ),
    );
    // The baseline shrinks by itself: what no longer matches goes as the
    // gate runs.
    final shrunk = baseline.without(match.noLongerMatching);
    String? failure;
    if (shrunk.size != baseline.size) {
      try {
        file.write(shrunk);
      } on FileSystemException catch (exception) {
        failure =
            'assay could not write the baseline to `${Baseline.fileName}`: '
            '${fileErrorText(exception)}.';
      }
    }
    final left = failure == null ? shrunk : baseline;
    final before = switch (grownSince?.before) {
      NoBeforeState() => Baseline.empty,
      BeforeText(:final text) => _baselineIn(text),
      _ => null,
    };
    final held = before?.fingerprints;
    return _Consulted(
      left: left,
      removed: baseline.size - left.size,
      known: match.known,
      grown: [
        if (held != null)
          for (final entry in left.entries)
            if (!held.contains(entry.fingerprint)) entry,
      ],
      comparedWith: before == null ? null : grownSince?.commit,
      beforeIsKnown: before != null,
      failure: failure,
    );
  }

  /// The baseline that [text] holds, the text of a baseline file as it was
  /// before, or `null` when it holds none that can be read.
  static Baseline? _baselineIn(String text) {
    try {
      return Baseline.parse(text);
    } on BaselineException {
      return null;
    }
  }

  /// The judgement at turn end: judges the changed files of [session] in
  /// [project] with both engines.
  ///
  /// The steps are those of the turn-end judgement. The configuration is
  /// loaded, and when it is in error the gate fails with the error as its
  /// message and judges nothing. The changed files are found, and of them
  /// the Dart files of the project that the configuration does not exclude
  /// are kept. The two engines run on those and what they found is merged.
  /// A changed Dart file that should be among them and is not is never
  /// left out: it is not judged, and fails the gate with the reason.
  /// The new suppressions are found, by comparing the changed files with
  /// their before-state. The baseline is checked for growth. Then the gate
  /// decides and writes the full report. With no changed file to judge no
  /// engine is run, and the gate passes unless the baseline grew.
  ///
  /// The baseline does not apply to a changed file: a blocking
  /// violation in one fails the gate also when the baseline knows it, and
  /// is marked as such. What the change added to the baseline fails the
  /// gate, whichever way the entries got there: every entry the baseline
  /// holds now and did not hold before the change. Before is the baseline
  /// file at the session base where the changed files come from git, and
  /// the baseline mark of the session where they come from the session
  /// ledger. An entry that this run removes because it no longer matches
  /// is not one the baseline holds now, and removing entries is never
  /// growth. Where the baseline before the change cannot be read, it is
  /// not known what was added, and no entry counts as added; the run says
  /// so among its notes.
  ///
  /// The changes the change made to the configuration are found as well:
  /// the configuration now against the one before the change, which is
  /// read from the options files at the session base where the changed
  /// files come from git, and from the configuration mark of the session
  /// where they come from the session ledger. They are listed and fail
  /// nothing. A configuration that is in error fails the gate as a
  /// configuration error, and is compared with nothing: its changes are
  /// listed once it is valid again. Where the session has no configuration
  /// mark there is nothing to compare with, and none is listed.
  ///
  /// [session] is the identifier of the session whose change is judged.
  /// Without one it is the most recently observed session of the project.
  ///
  /// [toAgent] says that the run is the turn-end hook of the agent of the
  /// session, which is handed the message of this run. Only then is the
  /// session observed here as by the other hooks, so that a session the
  /// gate sees first is first observed now; and only then is the session's
  /// record of what was delivered brought up to date. Only then, too, does
  /// the run say what the person is to be told, each thing once in a
  /// session: that the session was not observed from its start, so that
  /// what it committed before its session base is not judged, and how
  /// often the hook after an edit failed in it.
  ///
  /// Only then, too, is the agent blocked once in a state. A run that
  /// fails stores the state it fails in, a [BlockedState]: the change
  /// under judgement and everything that made the gate fail. A run that
  /// fails in the state the session holds from its last block is
  /// [GateRun.released]: the agent has changed nothing since it was told
  /// what fails, so it is let go, and the person is told that the gate
  /// still fails, at every such turn end. That is decided after the
  /// judgement and never in its place, and by nothing but the state: a run
  /// that passes forgets the state, and a run that cannot say what the
  /// change holds has none to compare, and blocks.
  ///
  /// A run that
  /// a person starts by hand writes nothing to the per-session store. It
  /// judges a session that was observed, and starts none; it reads the
  /// record and leaves it as it is: it shows what the agent would be told
  /// and tells the agent nothing, so the next gate run at turn end still
  /// hands over what is new. It releases nobody, and fails as often as it
  /// is run.
  ///
  /// Throws a [NoChangeToJudge] when nothing says what the change is, and
  /// an [UnknownSession] when a run by hand is given a [session] that was
  /// never observed.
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
        : toAgent
        ? observeSession(
            projectRoot: project.root,
            session: judgedSession,
            by: SessionObserver.turnEnd,
            configurationMark: () => ConfigurationMark.taken(project, rules),
            now: now,
            git: git,
          )
        // A run by hand starts no session: one that it named and that no
        // hook has observed would be a session with no change in it, which
        // passes, and would be the most recently observed one from then on.
        : SessionObservation.of(store.read(judgedSession)) ??
              (throw UnknownSession(
                judgedSession,
                known: knownSessions(project.root),
              ));
    final configuration = project.readConfiguration(rules);
    final file = BaselineFile(project.root);
    final (:baseline, :errors) = file.readOrError();
    final changes = configuration.errors.isEmpty && errors.isEmpty
        ? _changesOf(project, configuration, judgedSession, observation)
        : null;
    final judged = await _engines.judge(
      project,
      configuration,
      command: command,
      files: changes?.judged ?? const [],
      notJudged: changes?.notJudged ?? const [],
      otherConfigurationErrors: errors,
    );
    final analysis = judged.merged();
    final newSuppressions = changes == null
        ? const <NewSuppression>[]
        : _newSuppressionsOf(project, changes);
    final consulted = changes == null || baseline == null
        ? null
        : _consulted(
            project,
            file,
            baseline,
            judged,
            analysis,
            grownSince: (before: changes.source.baselineBefore(), commit: null),
          );
    final run = _decided(
      project,
      judged,
      total,
      GateInput(
        scope: ResultScope.changed,
        analysis: analysis,
        reportPath: GateReports.pathOf(
          scope: ResultScope.changed,
          session: judgedSession,
        ),
        changedFiles: [...?changes?.judged, ...?changes?.couldNotBeJudged],
        newSuppressions: newSuppressions,
        packagesNotFetched: _packagesNotFetched(project, configuration),
        configurationChanges: changes == null
            ? const []
            : configurationChangesBetween(
                _configurationBefore(project, changes.source),
                configuration,
              ),
        baseline: consulted?.forTheDecision,
        delivered: judgedSession == null
            ? null
            : DeliveredRecord.of(store.read(judgedSession)),
      ),
      consulted: consulted,
      notes: [
        ?changes?.note,
        if (consulted != null && !consulted.beforeIsKnown)
          _baselineBeforeNotKnown,
      ],
      warnings: [?changes?.warning],
    );
    if (!toAgent || judgedSession == null || observation == null) return run;
    final told = ToldRecord.of(store.read(judgedSession));
    final failures = HookLog(
      project.root,
    ).failuresOf(HookLog.afterEdit, since: observation.firstObserved);
    final late = !observation.fromItsStart && !told.firstSeenLate;
    final blockedIn = run.outcome.result.verdict == Verdict.fail
        ? _blockedStateOf(
            project,
            run.outcome.result,
            // Under a configuration in error the changed files were not
            // asked for, and are asked for now. So they are when this run
            // removed entries from the baseline: the baseline file is a
            // file of the change, and what it holds now is what the next
            // run finds.
            () =>
                (consulted != null && consulted.removed > 0
                    ? null
                    : changes?.paths) ??
                _changeOf(project, judgedSession, observation),
          )
        : null;
    var released = false;
    store.update(judgedSession, (state) {
      // The state is compared and replaced in one write of the store.
      released = blockedIn != null && blockedIn == BlockedState.of(state);
      return ToldRecord(
        firstSeenLate: late,
        afterEditFailures: failures,
      ).storedIn(
        run.outcome.delivered.storedIn(
          blockedIn?.storedIn(state) ?? BlockedState.forgottenIn(state),
        ),
      );
    });
    return run._answering(
      released: released,
      toPerson: [
        if (released) stillFailingNotice(run.outcome),
        if (late) firstSeenLateNotice(observation),
        if (failures > told.afterEditFailures)
          afterEditFailuresNotice(failures),
      ],
    );
  }

  /// The state the agent is blocked in by [result], a result of the gate
  /// that fails, in the change that [change] gives; `null` when it cannot
  /// be said what the change holds, because git does not name its files or
  /// one of them cannot be read. There is then no state to compare, and
  /// the gate blocks.
  ///
  /// The change is every file the source of the changed files names,
  /// judged or not, with a digest of what it holds now, and every file the
  /// change took away. Only a file under `.dart_tool/` is left out: assay
  /// writes there itself at every turn end, the full report and the state
  /// of the session, so with those files no state would ever be the same.
  static BlockedState? _blockedStateOf(
    Project project,
    AssayResult result,
    _ChangedPaths Function() change,
  ) {
    bool isOfTheChange(String file) =>
        !p.posix.split(p.posix.dirname(file)).contains(_keptByTools);
    try {
      final (:changed, :deleted) = change();
      return BlockedState.failing(
        result,
        changedFiles: {
          for (final file in changed.where(isOfTheChange))
            file:
                '${sha256.convert(File(project.absolutePath(file)).readAsBytesSync())}',
        },
        deletedFiles: deleted.where(isOfTheChange),
      );
    } on GitFailure {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  /// What a run at turn end says when it cannot tell what the change added
  /// to the baseline.
  static const _baselineBeforeNotKnown =
      'Baseline: what the baseline held before the change cannot be read, '
      'so it is not known which entries the change added, and none counts '
      'as added.';

  /// The directory in which the tools of Dart, and assay among them, keep
  /// what they write for a project.
  static const _keptByTools = '.dart_tool';

  /// The paths of the change under judgement of [session] in [project], as
  /// the source of its changed files names them, whatever the
  /// configuration says of them.
  ///
  /// Throws a [GitFailure] when git does not say what the change is.
  _ChangedPaths _changeOf(
    Project project,
    String session,
    SessionObservation observation,
  ) {
    final source = _sourceOf(project, session, observation).source;
    return (changed: source.changedFiles(), deleted: source.deletedFiles());
  }

  /// Whether [configuration], the configuration of [project], is in error
  /// because the packages of the project are not fetched: an options file
  /// it includes cannot be read, or cannot be compared with the preset it
  /// is the development variant of, and the project has no package
  /// `assay_lints`, which holds the presets, among its packages. That is
  /// so where the project has no package configuration, as after `flutter
  /// clean` and in a fresh checkout, and where the package configuration
  /// is older than the adoption of the preset.
  static bool _packagesNotFetched(
    Project project,
    Configuration configuration,
  ) =>
      configuration.errors.any(
        (error) => _whereAPackageIsMissing.contains(error.kind),
      ) &&
      project.pathOf(Preset.core.address) == null;

  /// The configuration errors a package that cannot be resolved leads to.
  static const Set<ConfigurationErrorKind> _whereAPackageIsMissing = {
    ConfigurationErrorKind.invalidInclude,
    ConfigurationErrorKind.presetNotComparable,
  };

  /// The configuration of [project] as it was before the change under
  /// judgement: what the configuration reader makes of the options files
  /// as [source] holds them.
  ///
  /// The reader is given the root options file and every file it asks for
  /// as [source] says the file was before the change: its text, or that
  /// there was no such file. A file of which [source] holds nothing is
  /// given as it is now. So it is for a file outside the project where the
  /// changed files come from git, such as the preset of a package, and for
  /// every file of a session that has no configuration mark.
  ///
  /// Throws a [GitFailure] when git does not say what a file held.
  Configuration _configurationBefore(
    Project project,
    ChangedFilesSource source,
  ) {
    String? before(Uri address) {
      final path = project.pathOf(address);
      final file = path != null && project.contains(path)
          ? project.relativePath(path)
          : null;
      return switch (source.optionsFileBefore(address, file: file)) {
        BeforeText(:final text) => text,
        NoBeforeState() => null,
        _ => project.optionsTextOf(address),
      };
    }

    final root = project.optionsFileAddress;
    return readConfiguration(
      optionsFile: root,
      // A project with no root options file is read as one with an empty
      // file, before the change as now.
      text: before(root) ?? '',
      readIncluded: before,
      rules: rules,
    );
  }

  /// The changed files of the change under judgement in [project], and
  /// which of them the gate judges under [configuration].
  ///
  /// They come from git where the project is in a repository: what differs
  /// from the session base of [session], which [observation] holds, and
  /// from the commit that is checked out where there is no session base.
  /// Where git has nothing to say about the project, and had nothing to
  /// say when the session was first observed, they come from the session
  /// ledger of [session].
  ///
  /// Throws a [GitFailure] when git has nothing to say about the project
  /// of a session that has a session base: git answered for the session
  /// before, and the session ledger is not taken in its place.
  _Changes _changesOf(
    Project project,
    Configuration configuration,
    String? session,
    SessionObservation? observation,
  ) {
    final (:source, :from, :warning) = _sourceOf(project, session, observation);
    // What the gate keeps is what assay's engine judges: the store's own
    // files and whatever else is under `.dart_tool/` are never among them.
    final judgedHere = {
      for (final path in project.judgedFiles(configuration))
        project.relativePath(path),
    };
    final exclusions = project.exclusionsOf(configuration);
    final onDisk = PathsOnDisk(project.root);
    // By its path as the file system lists it, each changed file the gate
    // judges, with the paths the source names it by.
    final judged = <String, List<String>>{};
    final couldNotBeJudged = <String, List<String>>{};
    final others = <String, _NotJudgedBecause>{};
    final changed = source.changedFiles();
    final deleted = source.deletedFiles();
    for (final named in changed) {
      // A source can spell a path otherwise than the file system does.
      final path = judgedHere.contains(named)
          ? named
          : onDisk.of(named) ?? named;
      if (judgedHere.contains(path)) {
        judged.putIfAbsent(path, () => []).add(named);
      } else if (!_isDart(path) && !_isDart(named)) {
        others[path] = _NotJudgedBecause.notDart;
      } else if (project.isInDirectoryWithoutSource(path)) {
        others[path] = _NotJudgedBecause.noSource;
      } else if (exclusions.excludesFile(project.absolutePath(path))) {
        others[path] = _NotJudgedBecause.excluded;
      } else {
        couldNotBeJudged.putIfAbsent(path, () => []).add(named);
      }
    }
    int count(_NotJudgedBecause why) =>
        others.values.where((because) => because == why).length;
    return _Changes(
      source: source,
      from: from,
      warning: warning,
      changed: changed,
      deleted: deleted,
      namedAs: {...judged, ...couldNotBeJudged},
      judged: judged.keys.toList()..sort(),
      couldNotBeJudged: couldNotBeJudged.keys.toList()..sort(),
      excluded: count(_NotJudgedBecause.excluded),
      notDart: count(_NotJudgedBecause.notDart),
      withoutSource: count(_NotJudgedBecause.noSource),
      separateRepositories: [
        for (final path in source.separateRepositoriesWithChanges())
          // One in a directory that holds no source of the project holds
          // nothing the gate would judge.
          if (!project.isInDirectoryWithoutSource('$path/file')) path,
      ],
    );
  }

  static bool _isDart(String path) => p.posix.extension(path) == '.dart';

  /// The new suppressions of [changes]: the suppressions in the changed
  /// files the gate judges that the before-state of their file does not
  /// hold, and those in the changed files it could not judge.
  ///
  /// They are read from the text of each file, so also from one that does
  /// not compile. The before-state is asked only for a file that holds a
  /// suppression now: no other file can hold a new one.
  static List<NewSuppression> _newSuppressionsOf(
    Project project,
    _Changes changes,
  ) => [
    for (final file in [...changes.judged, ...changes.couldNotBeJudged])
      if (placedSuppressionsOf(project.textOf(project.absolutePath(file)))
          case final now when now.isNotEmpty)
        ...newSuppressionsOf(
          file: file,
          now: now,
          before: changes.beforeStateOf(file),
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
    if (sessionBase != null) {
      // Git answered when the session was first observed, and the change
      // is what differs from what it gave then. The session ledger knows
      // less than git did, so it would let pass what git would name.
      final base = switch (sessionBase.commit) {
        final commit? => 'the session base ${_short(commit)}',
        null => 'a session base in a repository with no commit',
      };
      throw GitFailure(
        'The changed files cannot be read from git: the session `$session` '
        'has $base, which git gave when the session was first observed, and '
        'git has nothing to say about this project now, '
        '${repository == null ? 'where there is no `.git` any more' : 'although there is a `.git` at `$repository`'}. '
        'The session ledger does not stand in for it: it does not see a '
        'file that a shell command wrote. $_seeWhy',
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

  /// Decides the gate for [input], which holds what [judged] found, and
  /// writes the full report. [consulted] is what the run made of the
  /// baseline, or `null` when it consulted none: the result says the state
  /// of the baseline with it.
  GateRun _decided(
    Project project,
    BothEnginesRun judged,
    Stopwatch total,
    GateInput input, {
    _Consulted? consulted,
    List<String> notes = const [],
    List<String> warnings = const [],
  }) {
    final watch = Stopwatch()..start();
    final decided = decideGate(input);
    final outcome = consulted == null
        ? decided
        : GateOutcome(
            result: decided.result.withBaseline(consulted.state),
            delivered: decided.delivered,
          );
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
      reportFailure =
          'assay could not write the full report to `${outcome.reportPath}`: '
          '${fileErrorText(exception)}.';
    }
    return GateRun(
      outcome: outcome,
      timings: timings,
      notes: notes,
      warnings: warnings,
      reportFailure: reportFailure,
      baselineFailure: consulted?.failure,
    );
  }
}

/// What one run of the gate made of the baseline of the project.
final class _Consulted {
  _Consulted({
    required this.left,
    required this.removed,
    required this.known,
    required this.grown,
    required this.comparedWith,
    required this.beforeIsKnown,
    required this.failure,
  });

  /// The baseline as its file holds it after the run.
  final Baseline left;

  /// How many entries the run removed because they no longer match.
  final int removed;

  /// The fingerprints of the violations of the run that the baseline
  /// holds.
  final Set<Fingerprint> known;

  /// The entries the baseline holds now and did not hold before.
  final List<BaselineEntry> grown;

  /// The commit the baseline before was read at, or `null` where it was
  /// read at none.
  final String? comparedWith;

  /// Whether it is known what the baseline held before, so that [grown]
  /// says how it grew.
  final bool beforeIsKnown;

  /// What to tell the person when the baseline file could not be written,
  /// or `null` when it was written, or needed no writing.
  final String? failure;

  /// What the baseline says about the judgement, for the decision of the
  /// gate: with the growth records that [grown] belongs to.
  GateBaseline get forTheDecision {
    final stamps = {for (final entry in grown) entry.addedIn};
    return GateBaseline(
      known: known,
      growth: [
        for (final entry in grown)
          BaselineGrowthEntry(
            fingerprint: entry.fingerprint,
            addedIn: entry.addedIn,
          ),
      ],
      growthRecords: left.growth.where((record) => stamps.contains(record.seq)),
    );
  }

  /// The state of the baseline after the run, for the result.
  ResultBaseline get state => ResultBaseline(
    file: Baseline.fileName,
    size: left.size,
    removedNow: removed,
    growth: left.growth,
    known: known,
    sincePreviousCommit: switch (comparedWith) {
      final commit? => BaselineGrowthSince(commit: commit, added: grown.length),
      null => null,
    },
  );
}

/// Why the gate does not judge a changed file that it need not judge.
enum _NotJudgedBecause { excluded, notDart, noSource }

/// The paths of a change under judgement as the source of the changed
/// files names them: the changed files, and the files the change took
/// away.
typedef _ChangedPaths = ({List<String> changed, List<String> deleted});

/// The changed files of one change under judgement, and where they came
/// from.
final class _Changes {
  _Changes({
    required this.source,
    required this.from,
    required this.warning,
    required this.changed,
    required this.deleted,
    required Map<String, List<String>> namedAs,
    required this.judged,
    required this.couldNotBeJudged,
    required this.excluded,
    required this.notDart,
    required this.withoutSource,
    required this.separateRepositories,
  }) : _namedAs = namedAs;

  /// Where the changed files came from, which also answers what a file and
  /// the baseline were before the change.
  final ChangedFilesSource source;

  /// [source] in words, as the middle of a sentence.
  final String from;

  /// What to warn the person of, or `null`: that the changed files do not
  /// come from git although the project looks to be in a repository.
  final String? warning;

  /// Every changed file, of whatever kind and wherever it is, by the path
  /// [source] names it by.
  final List<String> changed;

  /// The files the change took away, each by the path [source] names it
  /// by.
  final List<String> deleted;

  /// The paths of the change as [source] names them.
  _ChangedPaths get paths => (changed: changed, deleted: deleted);

  /// By the path of a changed file as the file system lists it, the paths
  /// [source] names the file by.
  final Map<String, List<String>> _namedAs;

  /// The changed files the gate judges: the Dart files of the project that
  /// the configuration does not exclude, each by its path relative to the
  /// project root as the file system lists it.
  final List<String> judged;

  /// The changed Dart files that the configuration does not exclude and
  /// that are not among the files assay's engine judges all the same: a
  /// directory above such a file cannot be listed, or a link hides it. No
  /// engine can be run on one, and it fails the gate.
  final List<String> couldNotBeJudged;

  /// How many changed files the configuration excludes.
  final int excluded;

  /// How many changed files are no Dart files.
  final int notDart;

  /// How many changed files are in a directory that holds no file of the
  /// project, such as `.dart_tool/`.
  final int withoutSource;

  /// The submodules and the nested repositories below the project that
  /// hold a change, each by the path of its directory. Nothing in them is
  /// judged, and they change no verdict.
  final List<String> separateRepositories;

  /// Why each of [couldNotBeJudged] is not judged.
  List<CompileError> get notJudged => [
    for (final file in couldNotBeJudged)
      CompileError.notJudged(
        file: file,
        code: CompileError.fileCouldNotBeJudged,
        message:
            'assay could not judge this file: it is a changed Dart file that '
            'the configuration does not exclude, and it is not among the '
            'files assay finds in the project. A directory above it that '
            'cannot be read can hide it, and so can a link that leads back '
            'into the project.',
      ),
  ];

  /// The before-state of [file], one of [judged] and [couldNotBeJudged]:
  /// what [source] holds of it under one of the paths it names it by.
  BeforeState beforeStateOf(String file) {
    for (final named in _namedAs[file] ?? [file]) {
      final before = source.beforeStateOf(named);
      if (before is! NoBeforeState) return before;
    }
    return const NoBeforeState();
  }

  /// What a person is told of the changed files: where they came from, how
  /// many there are, how many of them are judged, and what the rest is.
  /// Every changed file is in exactly one of the counts. It closes with
  /// the [separateRepositories], whose changes are in none of them.
  String get note {
    final all =
        judged.length +
        couldNotBeJudged.length +
        excluded +
        notDart +
        withoutSource +
        deleted.length;
    final separate = switch (separateRepositories) {
      [] => '',
      [final one] =>
        ' Changes in `$one` were not judged because it is a separate '
            'repository.',
      [...final most, final last] =>
        ' Changes in ${most.map((path) => '`$path`').join(', ')} and '
            '`$last` were not judged because each is a separate repository.',
    };
    if (all == 0) return 'Changed files: $from. None changed.$separate';
    final rest = [
      if (excluded > 0) '$excluded that the configuration excludes',
      if (notDart == 1) '1 that is no Dart file',
      if (notDart > 1) '$notDart that are no Dart files',
      if (withoutSource > 0)
        '$withoutSource in a directory that holds no source of the project',
      if (deleted.isNotEmpty) '${deleted.length} that the change deleted',
      if (couldNotBeJudged.isNotEmpty)
        '${couldNotBeJudged.length} that could not be judged',
    ];
    return 'Changed files: $from. $all changed, ${judged.length} of them '
        'judged: the Dart files that the configuration does not exclude.'
        '${rest.isEmpty ? '' : ' The rest: ${rest.join(', ')}.'}$separate';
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

/// A run of the gate by hand was given a session that no hook of an agent
/// has observed. It is never taken for a session without a changed file:
/// that would pass.
@immutable
final class UnknownSession implements Exception {
  /// Creates the exception for [session], in a project whose [known]
  /// sessions are given with the most recently observed one first.
  UnknownSession(this.session, {required Iterable<String> known})
    : known = List.unmodifiable(known);

  /// The identifier that names no known session.
  final String session;

  /// The identifiers of the sessions that are known, the most recently
  /// observed one first.
  final List<String> known;

  /// The most known sessions that [toString] names.
  static const _named = 5;

  /// What is wrong and which sessions there are, in sentences.
  @override
  String toString() {
    final names = known.take(_named).map((name) => '`$name`').join(', ');
    final more = known.length - _named;
    final sessions = switch (known.length) {
      0 => 'No session is known in it.',
      1 => 'The session that is known is $names.',
      _ =>
        'The sessions that are known, the most recently observed one '
            'first, are $names${more > 0 ? ' and $more more' : ''}.',
    };
    return '`--session $session` names no session that is known in this '
        'project. $sessions';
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
    this.toPerson = const [],
    this.released = false,
    this.reportFailure,
    this.baselineFailure,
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

  /// What the gate tells the person, and not the agent, of the session at
  /// turn end, each a notice of a line or two: what the agent adapter
  /// shows the person beside its answer to the agent. Empty for a run by
  /// hand, and where there is nothing to tell that was not told before.
  /// Where the agent is [released] the first of them says that the gate
  /// still fails.
  final List<String> toPerson;

  /// Whether the agent is released from a gate that still fails: the gate
  /// fails at turn end in the state the agent of the session was last
  /// blocked in, so the agent was told what fails and has changed nothing
  /// since. The agent is then let go and handed nothing more, and the
  /// person is told, in the first of [toPerson]. The [outcome] is the
  /// judgement of this run all the same, and its verdict is that the gate
  /// fails. Never `true` for a run by hand, nor for a gate that passes.
  final bool released;

  /// What to tell the person when the full report could not be written, or
  /// `null` when it was written.
  final String? reportFailure;

  /// What to tell the person when the run could not remove from the
  /// baseline file the entries that no longer match, or `null`: the file
  /// was written, or the run had nothing to remove. Nothing was removed
  /// then, and the result says so.
  final String? baselineFailure;

  /// This run as the turn-end hook of an agent answers it: with whether
  /// the agent is [released], and with [toPerson] as what the person is
  /// told.
  GateRun _answering({
    required bool released,
    required List<String> toPerson,
  }) => GateRun(
    outcome: outcome,
    timings: timings,
    notes: notes,
    warnings: warnings,
    toPerson: toPerson,
    released: released,
    reportFailure: reportFailure,
    baselineFailure: baselineFailure,
  );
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
