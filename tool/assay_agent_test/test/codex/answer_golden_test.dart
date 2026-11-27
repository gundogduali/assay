/// The hooks of the agent plugin answer Codex as written by hand for the
/// states of the answer goldens of Claude Code.
///
/// Each state under `test/goldens/answers/` has the JSON result of `assay
/// gate --scope changed --since <mark>` that one session of a throwaway
/// repository went through (`.result.json`): a block, with a failure of the
/// hook after an edit to tell the person; the same state again, which
/// releases the agent; a pass with an advisory violation; and the same
/// again, which passes in silence. Under `test/goldens/codex_answers/` is
/// what the hook at turn end prints for Codex in each (`.answer.json`):
/// the block and the release are those of Claude Code, and the news of the
/// pass is shown to the person alone, the agent of Codex taking none. Each
/// answer is also read as strictly as Codex reads it.
library;

import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/codex_protocol.dart';
import '../support/fake_gate.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';

/// The states, in the order the session went through them, each with the
/// exit code of the gate, and whether Codex continues the turn and shows
/// the person something.
const List<({String state, int exitCode, bool blocks, bool shown})> _states = [
  (state: 'block', exitCode: 1, blocks: true, shown: true),
  (state: 'still_failing', exitCode: 1, blocks: false, shown: true),
  (state: 'pass_with_news', exitCode: 0, blocks: false, shown: true),
  (state: 'silent_pass', exitCode: 0, blocks: false, shown: false),
];

/// The states whose turn end is in the turn that the block before
/// continued: the release. The passes are the first turn ends of the turns
/// after it, which the person's prompts started.
const _continuing = {'still_failing'};

/// What the hook at turn end prints for Codex in [state].
String _answerOf(String state) => File(
  pathIn(
    Directory.current.path,
    'test/goldens/codex_answers/$state.answer.json',
  ),
).readAsStringSync();

/// The session the results of the goldens were written for, whose full
/// report they name.
const _session = 'abc123';

void main() {
  test('the answers to a session of Codex at turn end are those written by '
      'hand for the states, as of $codexTag', () async {
    final root = temporaryDirectory();
    final gate = FakeGate(const AssayNotStarted('not yet'));
    final hooks = AgentHooks(
      projectRoot: root,
      adapter: const CodexAdapter(),
      assay: AssayMeans(
        find: (_) => FoundAssay(['assay'], foundBy: 'PATH'),
        check: (command) async => UsableAssay(command, version: '0.1.0-dev'),
        marker: (_) => FakeMarker(),
        gate: (_) => gate,
      ),
    );
    await hooks.sessionStart(
      codexSessionStartInput('startup', {'session_id': _session}),
    );
    await hooks.afterEdit('{}');

    for (final (:state, :exitCode, :blocks, :shown) in _states) {
      gate.outcome = FakeGate.finished(
        'answers/$state.result.json',
        exitCode: exitCode,
      );
      final outcome = await hooks.turnEnd(
        codexStopInput({
          'session_id': _session,
          'stop_hook_active': _continuing.contains(state),
        }),
      );
      outcome.recordAnswered();

      expect(outcome.answer.out, _answerOf(state), reason: state);
      expect(outcome.answer.err, isEmpty, reason: state);
      expect(outcome.answer.exitCode, 0, reason: state);
      final read = readCodexStopOutput(outcome.answer.out);
      expect(read.blocks, blocks, reason: state);
      expect(read.shown != null, shown, reason: state);
      if (read.shown case final text?) {
        expect(
          text.length,
          lessThanOrEqualTo(personNoticeBudget),
          reason: state,
        );
      }
    }
  });
}
