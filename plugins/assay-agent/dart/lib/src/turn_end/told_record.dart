import 'dart:math' as math;

import 'package:assay_agent/src/session/session_store.dart';
import 'package:assay_agent/src/turn_end/turn_end_answer.dart';

/// The session's record of what the gate has told the person at turn end:
/// what is said once in a session, and not at every turn end after it.
///
/// It is one entry of the per-session store, and it only grows: what the
/// person was told once is not told again, also when another gate run of
/// the session stores less.
final class ToldRecord {
  /// Creates the record of a session whose person was told what the three
  /// say.
  const ToldRecord({
    this.firstSeenLate = false,
    this.afterEditFailures = 0,
    this.assayMissing = false,
  });

  /// The record that the per-session store keeps in [state], the state of
  /// a session; [nothing] for a session whose person was told nothing.
  ///
  /// Throws a [SessionStoreException] when the entry is not a record.
  factory ToldRecord.of(SessionState state) => switch (state[entry]) {
    null => nothing,
    {
      _firstSeenLate: final bool firstSeenLate,
      _afterEditFailures: final int afterEditFailures,
      _assayMissing: final bool assayMissing,
    } =>
      ToldRecord(
        firstSeenLate: firstSeenLate,
        afterEditFailures: afterEditFailures,
        assayMissing: assayMissing,
      ),
    _ => throw state.notA(entry, 'a record of what the person was told'),
  };

  /// The record of a session whose person was told nothing.
  static const nothing = ToldRecord();

  /// The name of the entry of the per-session store that holds the record.
  static const entry = 'toldPerson';

  static const _firstSeenLate = 'firstSeenLate';

  static const _afterEditFailures = 'afterEditFailures';

  static const _assayMissing = 'assayMissing';

  /// Whether the person was told that the session was not observed from
  /// its start.
  final bool firstSeenLate;

  /// How many failures of the hook after an edit the person was told of.
  final int afterEditFailures;

  /// Whether the person was told that the program assay could not be
  /// used: that it could not be started, was not found, or does not write
  /// the result schema the plugin reads.
  final bool assayMissing;

  /// [state], the state of a session in the per-session store, with this
  /// record added to the record it holds.
  ///
  /// It is what a gate run hands to [SessionStore.update].
  SessionState storedIn(SessionState state) {
    final stored = ToldRecord.of(state);
    return state.withEntry(entry, {
      _firstSeenLate: stored.firstSeenLate || firstSeenLate,
      _afterEditFailures: math.max(stored.afterEditFailures, afterEditFailures),
      _assayMissing: stored.assayMissing || assayMissing,
    });
  }

  @override
  String toString() =>
      'ToldRecord($firstSeenLate, $afterEditFailures, $assayMissing)';
}

/// The answer to the turn end of [session] in the project at
/// [projectRoot] where the program assay cannot be used, as [notice] tells
/// the person: it could not be started, is not found, or does not write
/// the result schema the plugin reads. The person is told once in the
/// session, and the agent is let go every time.
TurnEndAnswer turnEndWithoutAssay({
  required String projectRoot,
  required String session,
  required String notice,
}) {
  final store = SessionStore(projectRoot);
  bool toldBefore;
  try {
    toldBefore = ToldRecord.of(store.read(session)).assayMissing;
  } on SessionStoreException {
    toldBefore = false;
  }
  if (toldBefore) return TurnEndAnswer(TurnEndKind.couldNotRun);
  return TurnEndAnswer(
    TurnEndKind.couldNotRun,
    toPerson: [notice],
    record: () =>
        store.update(session, const ToldRecord(assayMissing: true).storedIn),
  );
}
