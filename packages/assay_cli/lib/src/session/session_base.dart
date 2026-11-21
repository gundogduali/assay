import 'package:meta/meta.dart';

/// The session base: the commit that was checked out when a session was
/// first observed. The change under judgement is what differs
/// from it, so an agent that commits during its turn is still judged on
/// everything it changed.
@immutable
final class SessionBase {
  /// The session base that is [commit], a commit by its full name.
  const SessionBase.commit(String this.commit);

  /// The session base of a session that was first observed in a
  /// repository with no commit yet: nothing of the project existed before.
  const SessionBase.noCommit() : commit = null;

  /// The commit, by its full name, or `null` where there was no commit.
  final String? commit;

  @override
  bool operator ==(Object other) =>
      other is SessionBase && other.commit == commit;

  @override
  int get hashCode => commit.hashCode;

  @override
  String toString() => 'SessionBase($commit)';
}
