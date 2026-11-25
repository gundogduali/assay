/// The three hooks of an agent in the plugin, with the agent adapter of
/// Claude Code, and with the program assay found, checked, marking and
/// judging as each test says.
library;

import 'dart:convert';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/fake_gate.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';

const _session = 'session-1';

String _input(Map<String, Object?> fields) =>
    jsonEncode({'session_id': _session, ...fields});

final String _start = _input({
  'hook_event_name': 'SessionStart',
  'source': 'startup',
});

final String _resumed = _input({
  'hook_event_name': 'SessionStart',
  'source': 'resume',
});

final String _stop = _input({'hook_event_name': 'Stop'});

String _written(String file) => _input({
  'hook_event_name': 'PostToolUse',
  'tool_name': 'Write',
  'tool_input': {'file_path': file, 'content': 'int a() => 1;\n'},
  'tool_response': {'type': 'create'},
});

/// The hooks of a project at [root], with the program found as [find]
/// says and checked as [check] says, with [marker], and with a gate that
/// fails.
AgentHooks _hooks(
  String root, {
  AssayLocation Function()? find,
  Future<AssayCheck> Function(List<String> command)? check,
  FakeMarker? marker,
}) => AgentHooks(
  projectRoot: root,
  adapter: const ClaudeCodeAdapter(),
  assay: AssayMeans(
    find: find ?? () => FoundAssay(['assay'], foundBy: 'PATH'),
    check:
        check ?? (command) async => UsableAssay(command, version: '0.1.0-dev'),
    marker: (_) => marker ?? FakeMarker(),
    gate: (_) => FakeGate.finding('answers/block.result.json'),
  ),
);

/// Expects [outcome] to answer nothing and let the agent go on.
void _expectNothing(HookOutcome outcome) {
  expect(outcome.answer.out, isEmpty);
  expect(outcome.answer.err, isEmpty);
  expect(outcome.answer.exitCode, 0);
}

Future<HookOutcome> _answered(Future<HookOutcome> turnEnd) async {
  final outcome = await turnEnd;
  outcome.recordAnswered();
  return outcome;
}

void main() {
  group('the hook at session start', () {
    test('observes the session with a mark that holds the results of the '
        'cross-file checks, answers nothing, and keeps the mark of a '
        'session it knows', () async {
      final root = temporaryDirectory();
      final marker = FakeMarker();
      final hooks = _hooks(root, marker: marker);

      _expectNothing(await hooks.sessionStart(_start));
      _expectNothing(await hooks.sessionStart(_resumed));

      expect(marker.calls.map((call) => call.crossFile), [true]);
      final observation = SessionObservation.of(
        SessionStore(root).read(_session),
      );
      expect(observation?.firstObservedBy, SessionObserver.sessionStart);
    });

    test('observes a session that goes on from earlier work as one that '
        'was continued', () async {
      final root = temporaryDirectory();

      await _hooks(root).sessionStart(_resumed);

      expect(
        SessionObservation.of(
          SessionStore(root).read(_session),
        )?.firstObservedBy,
        SessionObserver.sessionContinued,
      );
    });

    test('logs a malformed input and a mark that fails, and answers '
        'nothing', () async {
      final root = temporaryDirectory();
      final failing = FakeMarker(failure: const MarkFailure('no mark'));

      _expectNothing(await _hooks(root).sessionStart('[]'));
      _expectNothing(await _hooks(root, marker: failing).sessionStart(_start));

      expect(
        HookLog(
          root,
        ).failuresOf(HookLog.sessionStart, since: DateTime.utc(2000)),
        2,
      );
    });
  });

  group('the hook after an edit', () {
    test('records the touch of a file in the session ledger, and answers '
        'nothing', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a() => 1;\n');

      _expectNothing(
        await _hooks(root).afterEdit(_written(pathIn(root, 'lib/a.dart'))),
      );

      final ledger = SessionLedger.of(SessionStore(root).read(_session));
      expect(ledger.files.map((file) => file.path), ['lib/a.dart']);
    });

    test('records nothing for a tool that writes no file, and logs a '
        'malformed input', () async {
      final root = temporaryDirectory();
      final marker = FakeMarker();
      final hooks = _hooks(root, marker: marker);

      _expectNothing(
        await hooks.afterEdit(
          _input({
            'hook_event_name': 'PostToolUse',
            'tool_name': 'Read',
            'tool_input': <String, Object?>{},
          }),
        ),
      );
      _expectNothing(await hooks.afterEdit('no JSON'));

      expect(marker.calls, isEmpty);
      expect(
        HookLog(root).failuresOf(HookLog.afterEdit, since: DateTime.utc(2000)),
        1,
      );
    });
  });

  group('where the program assay is not found', () {
    test('the hooks at session start and after an edit do nothing, and the '
        'turn end tells the person once in the session and never holds '
        'the agent', () async {
      final root = temporaryDirectory();
      final marker = FakeMarker();
      final hooks = _hooks(
        root,
        find: () => const AssayNotFound('assay is nowhere.'),
        marker: marker,
      );

      _expectNothing(await hooks.sessionStart(_start));
      _expectNothing(await hooks.afterEdit(_written('lib/a.dart')));
      final first = await _answered(hooks.turnEnd(_stop));
      final second = await _answered(hooks.turnEnd(_stop));

      expect(marker.calls, isEmpty);
      expect(first.answer.exitCode, 0);
      expect(jsonDecode(first.answer.out), {
        'systemMessage': allOf(
          startsWith('assay gate: COULD NOT RUN - assay is nowhere.'),
          contains('install assay'),
          contains('said once in a session'),
        ),
      });
      _expectNothing(second);
    });
  });

  group('where the program assay does not write the result schema the '
      'plugin reads', () {
    test('it is checked once in the session, the hooks do nothing with it, '
        'and the turn end tells the person once that the gate could not '
        'run', () async {
      final root = temporaryDirectory();
      var checks = 0;
      final marker = FakeMarker();
      final hooks = _hooks(
        root,
        check: (_) async {
          checks++;
          return const UnusableAssay(
            'assay 0.1.0-dev writes the result schemas `assay.result/2`, '
            'and the agent plugin reads `assay.result/3`.',
          );
        },
        marker: marker,
      );

      _expectNothing(await hooks.sessionStart(_start));
      _expectNothing(await hooks.afterEdit(_written('lib/a.dart')));
      final first = await _answered(hooks.turnEnd(_stop));
      final second = await _answered(hooks.turnEnd(_stop));

      expect(checks, 1);
      expect(marker.calls, isEmpty);
      expect(jsonDecode(first.answer.out), {
        'systemMessage': allOf(
          startsWith('assay gate: COULD NOT RUN - assay 0.1.0-dev writes'),
          contains('install a version of assay that writes it'),
        ),
      });
      expect(first.answer.err, isNotEmpty);
      _expectNothing(second);
    });
  });

  group('the hook at turn end', () {
    test('blocks with the message where the gate fails', () async {
      final root = temporaryDirectory();
      final hooks = _hooks(root);
      await hooks.sessionStart(_start);

      final outcome = await hooks.turnEnd(_stop);

      expect(outcome.answer.exitCode, 0);
      expect(jsonDecode(outcome.answer.out), {
        'decision': 'block',
        'reason': startsWith('assay gate: FAIL'),
      });
    });

    test('records what the session was answered only once it is told the '
        'answer is out', () async {
      final root = temporaryDirectory();
      final hooks = _hooks(root);
      await hooks.sessionStart(_start);

      await hooks.turnEnd(_stop);
      final again = await hooks.turnEnd(_stop);

      expect(jsonDecode(again.answer.out), containsPair('decision', 'block'));
    });

    test('tells the person that it could not run on a malformed input, and '
        'lets the agent go', () async {
      final outcome = await _hooks(temporaryDirectory()).turnEnd('[]');

      expect(outcome.answer.exitCode, 0);
      expect(jsonDecode(outcome.answer.out), {
        'systemMessage': allOf(
          startsWith(
            'assay gate: COULD NOT RUN - The hook input is not a JSON object.',
          ),
          contains('turn-end hook of the agent plugin'),
        ),
      });
    });
  });
}
