import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/changes/git_changed_files.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/ledger/baseline_mark.dart';
import 'package:assay_cli/src/ledger/configuration_mark.dart';
import 'package:assay_cli/src/session/cross_file_mark.dart';
import 'package:assay_cli/src/session/ignored_files.dart';
import 'package:assay_cli/src/session/session_base.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:meta/meta.dart';

/// A hook of an agent that observes a session. Which of them observed a
/// session first says how much of the session lies before the moment it
/// was first observed, and so before its session base.
enum SessionObserver {
  /// The hook at session start, of a session that opens: nothing of the
  /// session lies before.
  sessionStart('session-start'),

  /// The hook at session start, of a session that goes on from earlier
  /// work, such as one that is resumed: when the per-session store holds
  /// nothing of it, what it did before is not known.
  sessionContinued('session-continued'),

  /// The hook after an edit: the session can have run commands before its
  /// first edit.
  afterEdit('after-edit'),

  /// The gate at turn end: the session can have done a turn's work before.
  turnEnd('turn-end');

  const SessionObserver(this.key);

  /// The name the per-session store holds the hook by.
  final String key;
}

/// What the first observation of a session is taken with: how the
/// configuration mark of the project is taken, the cross-file mark, which
/// files are source of the project, the clock, how git is run, and who is
/// told of a baseline file that cannot be read.
@immutable
final class ObservationMeans {
  /// Creates the means of an observation. Unless given, [now] is the clock
  /// of the machine, [git] is the git on the path, every file counts as
  /// source of the project, nobody is told of a baseline file that cannot
  /// be read, and the observation takes no cross-file mark.
  const ObservationMeans({
    required this.configurationMark,
    this.takeCrossFileMark,
    this.crossFileMark,
    this.isSource,
    this.now = DateTime.now,
    this.git = const GitProgram(),
    this.onUnreadableBaseline,
  });

  /// These means with [mark] as the cross-file mark.
  ObservationMeans withCrossFileMark(CrossFileMark mark) => ObservationMeans(
    configurationMark: configurationMark,
    takeCrossFileMark: takeCrossFileMark,
    crossFileMark: mark,
    isSource: isSource,
    now: now,
    git: git,
    onUnreadableBaseline: onUnreadableBaseline,
  );

  /// Takes the cross-file mark of the project: the results of the
  /// cross-file checks that stand now. [observeSessionWithCrossFileMark]
  /// asks it, only where it finds the session not observed yet, and
  /// [observeSession] never does. Without it no cross-file mark is taken.
  final Future<CrossFileMark> Function()? takeCrossFileMark;

  /// The cross-file mark of the session, already taken, which
  /// [observeSession] records; `null` where it records none.
  final CrossFileMark? crossFileMark;

  /// Takes the configuration mark of the project, from its options files
  /// as they are now. It is asked only by a call that finds the session not
  /// observed yet, so a later call reads no options file.
  final ConfigurationMark Function() configurationMark;

  /// Gives what says of a file, by its path relative to the project root
  /// with forward slashes, whether it is source of the project under the
  /// configuration as it is now: one that assay's engine judges where it
  /// is a Dart file. Only such a file is kept among the ignored files of
  /// the session, so that they stay few. It is asked only by a call that
  /// finds the session not observed yet, in a repository. Without it every
  /// file counts as source.
  final bool Function(String file) Function()? isSource;

  /// Gives the time.
  final DateTime Function() now;

  /// How git is run.
  final GitProgram git;

  /// Is told why, by the call that takes the baseline mark, when the
  /// baseline file cannot be read. That does not keep the session from
  /// being observed: its baseline mark then says that the baseline is not
  /// known.
  final void Function(BaselineException failure)? onUnreadableBaseline;
}

/// Records that the session [session] of the project at the directory
/// [projectRoot] is observed now by the hook [by], with [means], and
/// returns what the per-session store holds of the moment it was first
/// observed.
///
/// The first call for a session writes the time, the hook, the baseline
/// mark and the configuration mark of the session ledger and, where the
/// project is in a git repository, the session base, which is the commit
/// that is checked out, and the Dart files that git ignores at that
/// moment, and the cross-file mark where [means] holds one. All of it is
/// recorded once, in one write. A later call
/// writes nothing and returns what the first one recorded, whatever has
/// been committed since and whichever hook calls; and of commands that
/// observe a session at the same time, one records the moment and the
/// others return it.
///
/// It is what every command calls that sees a session: the hook at session
/// start, the hook after an edit and the gate at turn end. Whatever else
/// is taken at the moment a session is first observed is added to the same
/// write here, so that whichever command sees the session first takes all
/// of it.
///
/// Throws a [SessionStoreException] when the state of the session cannot
/// be read, and a [GitFailure] when git knows the project and does not say
/// which files it ignores.
SessionObservation observeSession({
  required String projectRoot,
  required String session,
  required SessionObserver by,
  required ObservationMeans means,
}) {
  final store = SessionStore(projectRoot);
  final seen = SessionObservation.of(store.read(session));
  if (seen != null) return seen;
  final git = GitChangedFiles.of(projectRoot, git: means.git);
  final observation = SessionObservation(
    firstObserved: means.now().toUtc(),
    firstObservedBy: by,
    base: git?.base,
    ignored: git == null
        ? null
        : IgnoredFiles(git.ignoredDartFiles(isSource: means.isSource?.call())),
  );
  final mark = BaselineMark.taken(
    projectRoot,
    onUnreadable: means.onUnreadableBaseline,
  );
  final configuration = means.configurationMark();
  final standing = means.crossFileMark;
  // Another command can have observed the session since it was read; the
  // state inside the write is the one that counts.
  final state = store.update(session, (state) {
    if (SessionObservation.of(state) != null) return state;
    final marked = configuration.storedIn(
      mark.storedIn(observation._storedIn(state)),
    );
    return standing?.storedIn(marked) ?? marked;
  });
  return SessionObservation.of(state) ?? observation;
}

/// Observes the session [session] of the project at [projectRoot] as
/// [observeSession] does, and where this call is the one that first
/// observes it, with the cross-file mark that the
/// [ObservationMeans.takeCrossFileMark] of [means] takes, in the same write: the results of the cross-file checks that stand at that
/// moment. A session that was observed already is returned as it is, and
/// no mark is taken.
///
/// It is what the hooks of an agent call, the hook at session start, the
/// hook after an edit and the gate at turn end, so that whichever sees the
/// session first takes the mark. Taking it runs the cross-file checks on
/// the whole project, once in a session.
///
/// Throws what [observeSession] throws.
Future<SessionObservation> observeSessionWithCrossFileMark({
  required String projectRoot,
  required String session,
  required SessionObserver by,
  required ObservationMeans means,
}) async {
  final seen = SessionObservation.of(SessionStore(projectRoot).read(session));
  final take = means.takeCrossFileMark;
  if (seen != null) return seen;
  return observeSession(
    projectRoot: projectRoot,
    session: session,
    by: by,
    means: take == null ? means : means.withCrossFileMark(await take()),
  );
}

/// The identifiers of the sessions of the project at the directory
/// [projectRoot] that are known: those that were observed, the most
/// recently observed one first. That is the one that was first observed
/// last; of sessions first observed at the same moment the one whose
/// identifier comes last is first, so that the order is the same on every
/// call. There is none in a project no session was ever observed in.
///
/// Throws a [SessionStoreException] when the state of a session cannot be
/// read.
List<String> knownSessions(String projectRoot) {
  final observed =
      [
        for (final state in SessionStore(projectRoot).sessions())
          if (SessionObservation.of(state)?.firstObserved case final at?)
            (session: state.session, firstObserved: at),
      ]..sort((a, b) {
        final byTime = b.firstObserved.compareTo(a.firstObserved);
        return byTime != 0 ? byTime : b.session.compareTo(a.session);
      });
  return [for (final known in observed) known.session];
}

/// The identifier of the most recently observed session of the project at
/// the directory [projectRoot]: the first of the [knownSessions]. It is
/// the session a person means who runs the gate by hand and names none.
/// `null` when no session of the project was ever observed.
///
/// Throws a [SessionStoreException] when the state of a session cannot be
/// read.
String? mostRecentlyObservedSession(String projectRoot) =>
    knownSessions(projectRoot).firstOrNull;

/// The moment a session was first observed, as the per-session store holds
/// it: when it was, which hook it was, what was checked out then, and
/// which Dart files git ignored then.
@immutable
final class SessionObservation {
  /// Creates the observation of a session first observed at
  /// [firstObserved] by the hook [firstObservedBy], with [base] as its
  /// session base and [ignored] as its ignored files.
  const SessionObservation({
    required this.firstObserved,
    this.firstObservedBy,
    this.base,
    this.ignored,
  });

  /// The name of the entry of the per-session store that holds the time a
  /// session was first observed at.
  static const entry = 'firstObserved';

  /// The name of the entry of the per-session store that holds the hook
  /// that first observed a session, by its [SessionObserver.key].
  static const observerEntry = 'firstObservedBy';

  /// The observation that the per-session store keeps in [state], the
  /// state of a session, or `null` for a session that was never observed.
  ///
  /// Throws a [SessionStoreException] when the entries are no observation.
  static SessionObservation? of(SessionState state) {
    final stored = state[entry];
    if (stored == null) return null;
    final at = stored is String ? DateTime.tryParse(stored) : null;
    if (at == null) {
      throw SessionStoreException(
        'The entry `$entry` of the session `${state.session}` in the '
        'per-session store is not the time a session was first observed '
        'at.',
      );
    }
    return SessionObservation(
      firstObserved: at.toUtc(),
      firstObservedBy: _observerOf(state),
      base: SessionBase.of(state),
      ignored: IgnoredFiles.of(state),
    );
  }

  static SessionObserver? _observerOf(SessionState state) {
    final stored = state[observerEntry];
    if (stored == null) return null;
    for (final hook in SessionObserver.values) {
      if (hook.key == stored) return hook;
    }
    throw SessionStoreException(
      'The entry `$observerEntry` of the session `${state.session}` in the '
      'per-session store is not a hook that observes a session.',
    );
  }

  /// When the session was first observed, in universal time.
  final DateTime firstObserved;

  /// The hook that first observed the session, or `null` where the
  /// per-session store does not say which it was.
  final SessionObserver? firstObservedBy;

  /// The session base, or `null` for a session that was first observed
  /// outside a repository.
  final SessionBase? base;

  /// The Dart files git ignored when the session was first observed, or
  /// `null` for a session that was first observed outside a repository,
  /// or by a version of assay that kept none.
  final IgnoredFiles? ignored;

  /// Whether the session was observed from its start: the hook at session
  /// start saw it first, as a session that opens. Only then is its session
  /// base known to be what was checked out before the session did
  /// anything. Any other hook can see a session first after it has
  /// committed, and so can the hook at session start where the session
  /// goes on from earlier work: what it committed before is then not part
  /// of the change the gate judges.
  bool get fromItsStart => firstObservedBy == SessionObserver.sessionStart;

  SessionState _storedIn(SessionState state) {
    final observed = state.withEntry(entry, firstObserved.toIso8601String());
    final by = firstObservedBy;
    final marked = by == null
        ? observed
        : observed.withEntry(observerEntry, by.key);
    final based = base?.storedIn(marked) ?? marked;
    return ignored?.storedIn(based) ?? based;
  }

  @override
  bool operator ==(Object other) =>
      other is SessionObservation &&
      other.firstObserved == firstObserved &&
      other.firstObservedBy == firstObservedBy &&
      other.base == base &&
      other.ignored == ignored;

  @override
  int get hashCode =>
      Object.hash(firstObserved, firstObservedBy, base, ignored);

  @override
  String toString() =>
      'SessionObservation($firstObserved, ${firstObservedBy?.key}, $base)';
}
