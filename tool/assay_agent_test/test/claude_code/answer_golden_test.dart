/// The hooks of the agent plugin answer Claude Code as the turn-end hook of
/// `assay_cli` answered it for the same states.
///
/// Each state under `test/goldens/answers/` is two files: what the hook
/// `assay gate --agent claude-code` of `assay_cli` printed at a turn end
/// (`.answer.json`), and the JSON result of `assay gate --scope changed
/// --since <mark>` for the same state, with a mark taken when the session
/// started (`.result.json`). They were written by `assay_cli` before the
/// hooks moved into the plugin, in one session of a throwaway repository
/// that adopts the development variant of the `recommended` preset: a
/// block, with a failure of the hook after an edit to tell the person; the
/// same state again, which releases the agent; a pass with an advisory
/// violation to hand over; and the same again, which passes in silence.
///
/// The plugin keeps what it keeps under its own directory, so the paths
/// of the full report and of the log of the hooks are its own; nothing
/// else differs.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/fake_gate.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';

/// The states, in the order the session went through them, each with the
/// exit code of the gate.
const _states = [
  ('block', 1),
  ('still_failing', 1),
  ('pass_with_news', 0),
  ('silent_pass', 0),
];

/// What the hook of `assay_cli` printed for [state], with the paths of
/// `assay_cli`'s own directory as the plugin's.
String _answerOf(String state) =>
    File(
          pathIn(
            Directory.current.path,
            'test/goldens/answers/$state.answer.json',
          ),
        )
        .readAsStringSync()
        .replaceAll(
          '.dart_tool/assay/reports/',
          '.dart_tool/assay_agent/reports/',
        )
        .replaceAll('.dart_tool/assay/ledger.log', HookLog.path);

String _input(Map<String, Object?> fields) =>
    jsonEncode({'session_id': 'abc123', ...fields});

void main() {
  test('the answers to a session at turn end are those of the hook of '
      'assay_cli for the same states', () async {
    final root = temporaryDirectory();
    final gate = FakeGate(const AssayNotStarted('not yet'));
    final hooks = AgentHooks(
      projectRoot: root,
      adapter: const ClaudeCodeAdapter(),
      assay: AssayMeans(
        find: (_) => FoundAssay(['assay'], foundBy: 'PATH'),
        check: (command) async => UsableAssay(command, version: '0.1.0-dev'),
        marker: (_) => FakeMarker(),
        gate: (_) => gate,
      ),
    );
    await hooks.sessionStart(
      _input({'hook_event_name': 'SessionStart', 'source': 'startup'}),
    );
    await hooks.afterEdit('{}');

    for (final (state, exitCode) in _states) {
      gate.outcome = FakeGate.finished(
        'answers/$state.result.json',
        exitCode: exitCode,
      );
      final outcome = await hooks.turnEnd(_input({'hook_event_name': 'Stop'}));
      outcome.recordAnswered();

      expect(outcome.answer.out, _answerOf(state), reason: state);
      expect(outcome.answer.err, isEmpty, reason: state);
      expect(outcome.answer.exitCode, 0, reason: state);
    }
  });
}
