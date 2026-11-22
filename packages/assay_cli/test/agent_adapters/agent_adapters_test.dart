/// The one list of the agents assay has an agent adapter for, and what an
/// adapter is: the reader of every hook input of its agent.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/temporary_project.dart';

void main() {
  group('the agents assay has an agent adapter for', () {
    test('are in one list, by the name the command line knows each by, and '
        'Claude Code is the one in it', () {
      expect(agentAdapters.keys, ['claude-code']);
      expect(agentAdapters['claude-code'], isA<ClaudeCodeAdapter>());
      expect(ClaudeCodeAdapter.name, 'claude-code');
    });

    test('are the agents `gate --agent`, `ledger record --agent` and '
        '`session start --agent` take, each of them and no other', () async {
      final root = await temporaryProject({'lib/a.dart': 'int one = 1;\n'});

      final gate = await runProgram(root, ['gate', '--help']);
      final ledger = await runProgram(root, ['ledger', 'record', '--help']);
      final session = await runProgram(root, ['session', 'start', '--help']);

      final names = '[${agentAdapters.keys.join(', ')}]';
      expect(gate.out, contains(names));
      expect(ledger.out, contains(names));
      expect(session.out, contains(names));
    });
  });

  group('the agent adapter of an agent reads every hook input of the '
      'agent, and reads what they have in common in one way:', () {
    const adapter = ClaudeCodeAdapter();
    String input(Map<String, Object?> fields) => jsonEncode(fields);

    test('the input at session start, the input at turn end and the '
        'input after an edit name the session', () {
      final start = adapter.readSessionStart(
        input({
          'session_id': 'abc123',
          'hook_event_name': 'SessionStart',
          'source': 'startup',
        }),
      );
      final turnEnd = adapter.readTurnEnd(
        input({'session_id': 'abc123', 'hook_event_name': 'Stop'}),
      );
      final touch = adapter.readFileTouch(
        input({
          'session_id': 'abc123',
          'hook_event_name': 'PostToolUse',
          'tool_name': 'Write',
          'tool_input': {'file_path': 'lib/a.dart', 'content': 'int a = 1;'},
        }),
      );

      expect(start.session, 'abc123');
      expect(turnEnd.session, 'abc123');
      expect(touch?.session, 'abc123');
    });

    test('an input that is no JSON object, names no session or is the one '
        'of another event is malformed for each, in the same words but for '
        'the event', () {
      String? saidBy(void Function() read) {
        try {
          read();
        } on FormatException catch (exception) {
          return exception.message;
        }
        return null;
      }

      for (final malformed in [
        'no JSON',
        '[]',
        input({'hook_event_name': '{event}'}),
        input({'hook_event_name': '{event}', 'session_id': ''}),
        input({'hook_event_name': '{event}', 'session_id': 7}),
        input({'hook_event_name': 'SessionEnd', 'session_id': 'abc123'}),
      ]) {
        final atStart = saidBy(
          () => adapter.readSessionStart(
            malformed.replaceAll('{event}', 'SessionStart'),
          ),
        );
        final atTurnEnd = saidBy(
          () => adapter.readTurnEnd(malformed.replaceAll('{event}', 'Stop')),
        );
        final afterEdit = saidBy(
          () => adapter.readFileTouch(
            malformed.replaceAll('{event}', 'PostToolUse'),
          ),
        );

        expect(atTurnEnd, isNotNull, reason: malformed);
        expect(
          atStart?.replaceAll('SessionStart', 'Stop'),
          atTurnEnd,
          reason: malformed,
        );
        expect(
          afterEdit?.replaceAll('PostToolUse', 'Stop'),
          atTurnEnd,
          reason: malformed,
        );
      }
    });
  });
}
