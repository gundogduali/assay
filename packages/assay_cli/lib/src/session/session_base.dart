import 'package:assay_cli/src/session/session_store.dart';
import 'package:meta/meta.dart';

/// The session base: the commit that was checked out when a session was
/// first observed. The change under judgement is what differs
/// from it, so an agent that commits during its turn is still judged on
/// everything it changed.
///
/// It is one entry of the per-session store. A session has none when it
/// was first observed outside a repository, or was never observed.
@immutable
final class SessionBase {
  /// The session base that is [commit], a commit by its full name.
  const SessionBase.commit(String this.commit);

  /// The session base of a session that was first observed in a
  /// repository with no commit yet: nothing of the project existed before.
  const SessionBase.noCommit() : commit = null;

  /// The name of the entry of the per-session store that holds the
  /// session base.
  static const entry = 'sessionBase';

  /// The session base that the per-session store keeps in [state], the
  /// state of a session, or `null` when it keeps none.
  ///
  /// Throws a [SessionStoreException] when the entry is no session base.
  static SessionBase? of(SessionState state) => switch (state[entry]) {
    null => null,
    {'commit': final String commit} => SessionBase.commit(commit),
    {'commit': null} => const SessionBase.noCommit(),
    _ => throw SessionStoreException(
      'The entry `$entry` of the session `${state.session}` in the '
      'per-session store is not a session base.',
    ),
  };

  /// The commit, by its full name, or `null` where there was no commit.
  final String? commit;

  /// [state], the state of a session in the per-session store, with this
  /// session base as the one of the session.
  SessionState storedIn(SessionState state) =>
      state.withEntry(entry, {'commit': commit});

  @override
  bool operator ==(Object other) =>
      other is SessionBase && other.commit == commit;

  @override
  int get hashCode => commit.hashCode;

  @override
  String toString() => 'SessionBase($commit)';
}
