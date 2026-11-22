import 'dart:math' as math;

import 'package:assay_cli/src/session/session_store.dart';
import 'package:meta/meta.dart';

/// The session's record of what the gate has told the person at turn end:
/// what is said once in a session, and not at every turn end after it.
///
/// It is one entry of the per-session store, and it only grows: what the
/// person was told once is not told again, also when another gate run of
/// the session stores less.
@immutable
final class ToldRecord {
  /// Creates the record of a session whose person was told what the two
  /// say.
  const ToldRecord({this.firstSeenLate = false, this.afterEditFailures = 0});

  /// The record that the per-session store keeps in [state], the state of
  /// a session; [nothing] for a session whose person was told nothing.
  ///
  /// Throws a [SessionStoreException] when the entry is not a record.
  factory ToldRecord.of(SessionState state) => switch (state[entry]) {
    null => nothing,
    {
      _firstSeenLate: final bool firstSeenLate,
      _afterEditFailures: final int afterEditFailures,
    } =>
      ToldRecord(
        firstSeenLate: firstSeenLate,
        afterEditFailures: afterEditFailures,
      ),
    _ => throw SessionStoreException(
      'The entry `$entry` of the session `${state.session}` in the '
      'per-session store is not a record of what the person was told.',
    ),
  };

  /// The record of a session whose person was told nothing.
  static const nothing = ToldRecord();

  /// The name of the entry of the per-session store that holds the record.
  static const entry = 'toldPerson';

  static const _firstSeenLate = 'firstSeenLate';

  static const _afterEditFailures = 'afterEditFailures';

  /// Whether the person was told that the session was not observed from
  /// its start.
  final bool firstSeenLate;

  /// How many failures of the hook after an edit the person was told of.
  final int afterEditFailures;

  /// [state], the state of a session in the per-session store, with this
  /// record added to the record it holds.
  ///
  /// It is what a gate run hands to [SessionStore.update].
  SessionState storedIn(SessionState state) {
    final stored = ToldRecord.of(state);
    return state.withEntry(entry, {
      _firstSeenLate: stored.firstSeenLate || firstSeenLate,
      _afterEditFailures: math.max(stored.afterEditFailures, afterEditFailures),
    });
  }

  @override
  bool operator ==(Object other) =>
      other is ToldRecord &&
      other.firstSeenLate == firstSeenLate &&
      other.afterEditFailures == afterEditFailures;

  @override
  int get hashCode => Object.hash(firstSeenLate, afterEditFailures);

  @override
  String toString() => 'ToldRecord($firstSeenLate, $afterEditFailures)';
}
