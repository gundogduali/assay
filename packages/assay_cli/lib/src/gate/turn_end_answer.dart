import 'dart:io';

import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/gate/blocked_state.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/gate/observed_session.dart';
import 'package:assay_cli/src/gate/person_notice.dart';
import 'package:assay_cli/src/gate/told_record.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:assay_cli/src/session/hook_log.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// The run [run] of the gate as the turn-end hook of the agent of
/// [session] answers it, in [project]: with whether the agent is released,
/// and with what the person is told.
///
/// A run that fails in the state the session holds from its last block
/// releases the agent. [change] gives the paths of the change under
/// judgement, and is asked only when the run fails.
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
  ChangedPaths Function() change,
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
      ? _blockedStateOf(project, run.outcome.result, change)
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
BlockedState? _blockedStateOf(
  Project project,
  AssayResult result,
  ChangedPaths Function() change,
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

/// The directory in which the tools of Dart, and assay among them, keep
/// what they write for a project.
const _keptByTools = '.dart_tool';
