import 'dart:io';

import 'package:assay_agent/src/paths.dart';
import 'package:assay_agent/src/session/project_marker.dart';
import 'package:assay_agent/src/session/session_store.dart';

/// A hook of an agent that observes a session. Which of them observed a
/// session first says how much of the session lies before the moment it
/// was first observed, and so before its mark.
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

/// What the first observation of a session is taken with: what takes the
/// mark of the project, whether the mark holds the results of the
/// cross-file checks, and the clock.
final class ObservationMeans {
  /// Creates the means of an observation. Unless given, [now] is the clock
  /// of the machine, and the mark holds no results of the cross-file
  /// checks.
  const ObservationMeans({
    required this.marker,
    this.crossFile = false,
    this.now = DateTime.now,
  });

  /// Takes the mark of the project, where the observation is the first of
  /// the session.
  final ProjectMarker marker;

  /// Whether the mark holds the results of the cross-file checks that
  /// stand: what the hooks of an agent ask, so that whichever sees the
  /// session first takes them. Taking them runs the cross-file checks on
  /// the whole project, once in a session.
  final bool crossFile;

  /// Gives the time.
  final DateTime Function() now;
}

/// Records that the session [session] of the project at the directory
/// [projectRoot] is observed now by the hook [by], with [means], and
/// returns what the per-session store holds of the moment it was first
/// observed.
///
/// The first call for a session has the mark of the project taken, with
/// the results of the cross-file checks where [means] asks for them, into
/// a mark file of the session under `.dart_tool/assay_agent/marks/`, and
/// records the time, the hook and the path of that file, in one write. A
/// later call takes no mark, writes nothing and returns what the first one
/// recorded, whichever hook calls; and of commands that observe a session
/// at the same time, one records the moment and the others return it, and
/// remove the marks they took.
///
/// It is what every command calls that sees a session: the hook at session
/// start, the hook after an edit and the gate at turn end. Whatever else
/// is taken at the moment a session is first observed is added to the same
/// write here, so that whichever command sees the session first takes all
/// of it.
///
/// Throws a [SessionStoreException] when the state of the session cannot
/// be read, and a [MarkFailure] when no mark is taken; nothing is recorded
/// then.
Future<SessionObservation> observeSession({
  required String projectRoot,
  required String session,
  required SessionObserver by,
  required ObservationMeans means,
}) async {
  final store = SessionStore(projectRoot);
  final seen = SessionObservation.of(store.read(session));
  if (seen != null) return seen;
  final mark = SessionMark(
    MarkFiles.pathOf(session),
    crossFile: means.crossFile,
  );
  final file = projectPath(projectRoot, mark.path);
  try {
    Directory(parentOf(file)).createSync(recursive: true);
    await means.marker.mark(
      projectRoot: projectRoot,
      out: file,
      crossFile: means.crossFile,
    );
    final observation = SessionObservation(
      firstObserved: means.now().toUtc(),
      firstObservedBy: by,
      mark: mark,
    );
    // Another command can have observed the session since it was read;
    // the state inside the write is the one that counts.
    final state = store.update(session, (state) {
      if (SessionObservation.of(state) != null) return state;
      return observation._storedIn(state);
    });
    final stored = SessionObservation.of(state) ?? observation;
    if (stored.mark?.path != mark.path) _remove(file);
    return stored;
  } on Object {
    _remove(file);
    rethrow;
  }
}

/// Takes the mark of the session [session] of the project at the directory
/// [projectRoot] again, with [means], in place of the mark at [refused],
/// which assay could not use, and returns the observation with the new
/// mark. The rest of the observation stays as it was: when and by which
/// hook the session was first observed.
///
/// The new mark says that it was taken again, so that a mark is taken
/// again once in a session at most; a session whose mark is no longer the
/// one at [refused] is left as it is, as another command took it again.
///
/// Throws a [SessionStoreException] when the state of the session cannot
/// be read, and a [MarkFailure] when no mark is taken; nothing is recorded
/// then.
Future<SessionObservation> takeMarkAgain({
  required String projectRoot,
  required String session,
  required SessionMark refused,
  required ObservationMeans means,
}) async {
  final mark = SessionMark(
    MarkFiles.pathOf(session),
    crossFile: means.crossFile,
    takenAgain: true,
  );
  final file = projectPath(projectRoot, mark.path);
  try {
    Directory(parentOf(file)).createSync(recursive: true);
    await means.marker.mark(
      projectRoot: projectRoot,
      out: file,
      crossFile: means.crossFile,
    );
    final state = SessionStore(projectRoot).update(session, (state) {
      if (SessionMark._of(state)?.path != refused.path) return state;
      return state.withEntry(SessionMark._entry, mark._toJson());
    });
    final stored = SessionObservation.of(state);
    if (stored?.mark?.path != mark.path) {
      _remove(file);
    } else if (refused.path != mark.path) {
      _remove(projectPath(projectRoot, refused.path));
    }
    return stored ?? SessionObservation(firstObserved: means.now(), mark: mark);
  } on Object {
    if (refused.path != mark.path) _remove(file);
    rethrow;
  }
}

/// Removes the file at [path], where there is one and it can be removed.
void _remove(String path) {
  try {
    File(path).deleteSync();
  } on FileSystemException {
    return;
  }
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
/// the session a person means who names none. `null` when no session of
/// the project was ever observed.
///
/// Throws a [SessionStoreException] when the state of a session cannot be
/// read.
String? mostRecentlyObservedSession(String projectRoot) =>
    knownSessions(projectRoot).firstOrNull;

/// The mark of a session: the file the mark of the project was taken into
/// when the session was first observed. assay judges the change of the
/// session against it.
final class SessionMark {
  /// Creates the mark in the file at [path], a path relative to the project
  /// root with forward slashes, which holds the results of the cross-file
  /// checks where [crossFile] says so, and which was taken again where
  /// [takenAgain] says so.
  const SessionMark(
    this.path, {
    required this.crossFile,
    this.takenAgain = false,
  });

  /// The path of the mark file, relative to the project root, with forward
  /// slashes.
  final String path;

  /// Whether the mark holds the results of the cross-file checks that
  /// stood.
  final bool crossFile;

  /// Whether the mark was taken again during the session, in place of one
  /// that assay could not use: see [takeMarkAgain].
  final bool takenAgain;

  static SessionMark? _of(SessionState state) => switch (state[_entry]) {
    null => null,
    {'path': final String path, 'crossFile': final bool crossFile} &&
            final Map<String, Object?> entry
        when _isMarkFile(path) =>
      SessionMark(
        path,
        crossFile: crossFile,
        takenAgain: entry['takenAgain'] == true,
      ),
    _ => throw state.notA(_entry, 'the mark of a session'),
  };

  static const _entry = 'mark';

  /// Whether [path] is the path of a mark file in the directory of the
  /// marks itself: a path that leads elsewhere is never handed to assay.
  static bool _isMarkFile(String path) {
    final name = path.split('/').last;
    return path == '${MarkFiles.directory}/$name' &&
        MarkFiles.sessionNameIn(name) != null;
  }

  Map<String, Object?> _toJson() => {
    'path': path,
    'crossFile': crossFile,
    if (takenAgain) 'takenAgain': true,
  };

  @override
  String toString() =>
      'SessionMark($path, crossFile: $crossFile, takenAgain: $takenAgain)';
}

/// The moment a session was first observed, as the per-session store holds
/// it: when it was, which hook it was, and the mark of the project taken
/// then.
final class SessionObservation {
  /// Creates the observation of a session first observed at
  /// [firstObserved] by the hook [firstObservedBy], with [mark] as its
  /// mark.
  const SessionObservation({
    required this.firstObserved,
    this.firstObservedBy,
    this.mark,
  });

  /// The name of the entry of the per-session store that holds the time a
  /// session was first observed at.
  static const entry = 'firstObserved';

  /// The name of the entry of the per-session store that holds the hook
  /// that first observed a session, by its [SessionObserver.key].
  static const observerEntry = 'firstObservedBy';

  /// The name of the entry of the per-session store that holds the mark of
  /// a session.
  static const String markEntry = SessionMark._entry;

  /// The observation that the per-session store keeps in [state], the
  /// state of a session, or `null` for a session that was never observed.
  ///
  /// Throws a [SessionStoreException] when the entries are no observation.
  static SessionObservation? of(SessionState state) {
    final stored = state[entry];
    if (stored == null) return null;
    final at = stored is String ? DateTime.tryParse(stored) : null;
    if (at == null) {
      throw state.notA(entry, 'the time a session was first observed at');
    }
    return SessionObservation(
      firstObserved: at.toUtc(),
      firstObservedBy: _observerOf(state),
      mark: SessionMark._of(state),
    );
  }

  static SessionObserver? _observerOf(SessionState state) {
    final stored = state[observerEntry];
    if (stored == null) return null;
    for (final hook in SessionObserver.values) {
      if (hook.key == stored) return hook;
    }
    throw state.notA(observerEntry, 'a hook that observes a session');
  }

  /// When the session was first observed, in universal time.
  final DateTime firstObserved;

  /// The hook that first observed the session, or `null` where the
  /// per-session store does not say which it was.
  final SessionObserver? firstObservedBy;

  /// The mark of the session, or `null` where the per-session store keeps
  /// none.
  final SessionMark? mark;

  /// Whether the session was observed from its start: the hook at session
  /// start saw it first, as a session that opens. Only then is its mark
  /// known to be the state of the project before the session did
  /// anything. Any other hook can see a session first after it has
  /// committed, and so can the hook at session start where the session
  /// goes on from earlier work: what it committed before is then not part
  /// of the change the gate judges.
  bool get fromItsStart => firstObservedBy == SessionObserver.sessionStart;

  /// [state] with the time, the hook and the mark of this observation.
  SessionState _storedIn(SessionState state) {
    var observed = state.withEntry(entry, firstObserved.toIso8601String());
    if (firstObservedBy case final by?) {
      observed = observed.withEntry(observerEntry, by.key);
    }
    if (mark case final mark?) {
      observed = observed.withEntry(markEntry, mark._toJson());
    }
    return observed;
  }

  @override
  String toString() =>
      'SessionObservation($firstObserved, ${firstObservedBy?.key}, $mark)';
}
