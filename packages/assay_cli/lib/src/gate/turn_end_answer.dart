import 'package:assay_cli/src/gate/blocked_state.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/gate/observed_session.dart';
import 'package:assay_cli/src/gate/person_notice.dart';
import 'package:assay_cli/src/gate/told_record.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/session/hook_log.dart';
import 'package:assay_cli/src/session/session_store.dart';

/// The run [run] of the gate as the turn-end hook of the agent of
/// [session] answers it, in [project]: with whether the agent is released,
/// and with what the person is told.
///
/// A run that fails in the state the session holds from its last block
/// releases the agent. The state is that of the change the result of the
/// run records.
///
/// Nothing is written to the per-session store here. What the session
/// keeps of the answer is written by [GateRun.recordAnswered] of the run
/// that is returned, which the hook calls once the answer is out: the
/// record of what was delivered and of what the person was told is brought
/// up to date, a run that fails stores the state it fails in, and a run
/// that passes forgets the state.
GateRun answeredAtTurnEnd(
  Project project,
  ObservedSession session,
  GateRun run,
) {
  final store = SessionStore(project.root);
  final observation = session.observation;
  final kept = store.read(session.id);
  final told = ToldRecord.of(kept);
  final failures = HookLog(
    project.root,
  ).failuresOf(HookLog.afterEdit, since: observation.firstObserved);
  final late = !observation.fromItsStart && !told.firstSeenLate;
  final blockedIn = run.outcome.result.verdict == Verdict.fail
      ? _blockedStateOf(run.outcome.result)
      : null;
  final released = blockedIn != null && blockedIn == BlockedState.of(kept);
  return run.answering(
    released: released,
    toPerson: [
      if (released) stillFailingNotice(run.outcome),
      if (late) firstSeenLateNotice(observation),
      if (failures > told.afterEditFailures) afterEditFailuresNotice(failures),
    ],
    record: () => store.update(
      session.id,
      (state) =>
          ToldRecord(firstSeenLate: late, afterEditFailures: failures).storedIn(
            run.outcome.delivered.storedIn(
              blockedIn?.storedIn(state) ?? BlockedState.forgottenIn(state),
            ),
          ),
    ),
  );
}

/// The state the agent is blocked in by [result], a result of the gate
/// that fails, in the change it records; `null` when it cannot be said what
/// the change holds, because git does not name its files or one of them
/// cannot be read. There is then no state to compare, and the gate blocks.
///
/// The change is every file the source of the changed files names, judged
/// or not, with a digest of what it holds now, and every file the change
/// took away, but those under `.dart_tool/`, as the result records it.
BlockedState? _blockedStateOf(AssayResult result) {
  final change = result.gate?.run.change;
  if (change == null || !change.isWhole) return null;
  return BlockedState.failing(
    result,
    changedFiles: {
      for (final MapEntry(key: file, value: digest) in change.files.entries)
        file: digest ?? '',
    },
    deletedFiles: change.deleted,
  );
}
