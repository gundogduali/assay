/// The agent adapter of Claude Code at turn end, in memory: the hook input
/// and an answer of the turn end built by hand in, standard output,
/// standard error and an exit code out.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

const _adapter = ClaudeCodeAdapter();

/// The input Claude Code gives a hook of its event `Stop`, which runs when
/// the agent has finished responding, with [more] added or in place of its
/// fields. The fields are the ones its hook documentation names.
String _hookInput([Map<String, Object?> more = const {}]) => jsonEncode({
  'session_id': 'abc123',
  'transcript_path': '/Users/someone/.claude/projects/p/abc123.jsonl',
  'cwd': '/work/project',
  'permission_mode': 'default',
  'hook_event_name': 'Stop',
  'stop_hook_active': false,
  'last_assistant_message': 'I have completed the refactoring.',
  'background_tasks': <Object?>[],
  'session_crons': <Object?>[],
  ...more,
});

/// The same input without the field named [field].
String _hookInputWithout(String field) => jsonEncode(
  (jsonDecode(_hookInput()) as Map<String, Object?>)..remove(field),
);

/// Matches the [FormatException] of an input that is not a turn-end input,
/// whose message [message] matches.
Matcher _malformed(Object message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', message),
);

/// What [answer] holds on standard output, read as the one JSON object a
/// hook of Claude Code may print there.
Map<String, Object?> _jsonOf(HookAnswer answer) {
  expect(answer.out, endsWith('}\n'));
  expect(answer.out.trim(), isNot(contains('\n')));
  return jsonDecode(answer.out) as Map<String, Object?>;
}

const _message =
    'assay gate: FAIL - scope: changed files - 1 blocking, 0 advisory, 1 '
    'changed file\nNext: fix the blocking violations.';

const _news =
    'assay gate: PASS - scope: changed files - 0 blocking, 1 advisory, 1 '
    'changed file\nNext: nothing is required.';

const _late = 'assay gate: this session was first seen late.';

void main() {
  group('what the agent adapter of Claude Code answers at turn end', () {
    test('when the agent is released from a gate that still fails: exit '
        'code 0 and a JSON object that holds the notice for the person '
        'and nothing else, so that nothing blocks the stop and the agent '
        'is handed nothing more', () {
      const notice =
          'assay gate: STILL FAILING - 1 blocking, 0 advisory, 1 changed '
          'file\n'
          'The agent stopped without changing anything.\n'
          'Full report: .dart_tool/assay_agent/reports/gate-changed-s-a.txt';

      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.stillFailing, toPerson: [notice]),
      );

      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer), {'systemMessage': notice});
    });

    test('to a gate that fails: exit code 0 and a JSON object that blocks '
        'the stop with the message as its reason, so that the agent does '
        'not stop and sees the message', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.block, toAgent: _message),
      );

      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer), {'decision': 'block', 'reason': _message});
    });

    test('to a gate that passes with something new to hand over: exit '
        'code 0 and a JSON object that carries the message as additional '
        'context of the event, so that the agent sees it and goes on for '
        'one round', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.passWithNews, toAgent: _news),
      );

      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer), {
        'hookSpecificOutput': {
          'hookEventName': 'Stop',
          'additionalContext': _news,
        },
      });
    });

    test('to a gate that passes with nothing new: exit code 0 and no '
        'output, so that the agent stops', () {
      final answer = _adapter.answerTo(TurnEndAnswer(TurnEndKind.silentPass));

      expect(answer.exitCode, 0);
      expect(answer.out, isEmpty);
      expect(answer.err, isEmpty);
    });

    test('when the gate could not run: exit code 0 and a JSON object that '
        'holds a message for the person and nothing else, so that the '
        'agent stops and is handed nothing, and the person is shown why '
        'nothing was judged', () {
      const toPerson =
          'assay gate: COULD NOT RUN - The standard analysis command did '
          'not end within 300 seconds and was stopped.\n'
          'The change of this turn was not judged.';

      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.couldNotRun, toPerson: [toPerson]),
      );

      expect(answer.exitCode, 0);
      expect(_jsonOf(answer), {'systemMessage': toPerson});
      // For whoever starts the hook by hand, and for the debug log of the
      // agent: it shows neither to the agent.
      expect(answer.err, '$toPerson\n');
    });

    test('when the gate could not run and the person was told so before '
        'in the session: exit code 0 and nothing at all', () {
      final answer = _adapter.answerTo(TurnEndAnswer(TurnEndKind.couldNotRun));

      expect(answer.exitCode, 0);
      expect(answer.out, isEmpty);
      expect(answer.err, isEmpty);
    });

    test('with something to tell the person besides: the same answer to '
        'the agent, and the notices for the person in the same JSON '
        'object, one to a line', () {
      final block = _adapter.answerTo(
        TurnEndAnswer(
          TurnEndKind.block,
          toAgent: _message,
          toPerson: [_late, 'second'],
        ),
      );
      final handOver = _adapter.answerTo(
        TurnEndAnswer(
          TurnEndKind.passWithNews,
          toAgent: _news,
          toPerson: [_late],
        ),
      );

      expect(_jsonOf(block), {
        'decision': 'block',
        'reason': _message,
        'systemMessage': '$_late\nsecond',
      });
      expect(_jsonOf(handOver), {
        'hookSpecificOutput': {
          'hookEventName': 'Stop',
          'additionalContext': _news,
        },
        'systemMessage': _late,
      });
      for (final answer in [block, handOver]) {
        expect(answer.exitCode, 0);
        expect(answer.err, isEmpty);
      }
    });

    test('to a gate that passes with nothing new and something to tell the '
        'person: the message for the person alone, so that the agent stops '
        'and is handed nothing', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.silentPass, toPerson: [_late]),
      );

      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer), {'systemMessage': _late});
    });

    test('with the warnings of the run on standard error, one to a line, '
        'which change no answer', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(
          TurnEndKind.block,
          toAgent: _message,
          warnings: ['warning: one', 'warning: two'],
        ),
      );

      expect(_jsonOf(answer), {'decision': 'block', 'reason': _message});
      expect(answer.err, 'warning: one\nwarning: two\n');
    });

    test('where the plugin was asked to end: nothing, with the exit code '
        'of a program that the signal ended, which is never 2', () {
      for (final (signal, code) in [
        (ProcessSignal.sigint, 130),
        (ProcessSignal.sigterm, 143),
      ]) {
        final answer = _adapter.answerTo(
          TurnEndAnswer(TurnEndKind.ended, endedBy: signal),
        );

        expect(answer.exitCode, code);
        expect(answer.out, isEmpty);
      }
    });

    test('with a message that holds quotes, line breaks and characters '
        'outside ASCII as one JSON object on one line', () {
      const message = 'Do not write "dynamic" here:\n\tça va — 日本語 \\ done.';

      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.block, toAgent: message),
      );

      expect(_jsonOf(answer)['reason'], message);
    });
  });

  group("what Claude Code's hook input at turn end says", () {
    test('the session whose turn ends', () {
      expect(_adapter.readTurnEnd(_hookInput()).session, 'abc123');
    });

    test('the same whether or not the agent is already continuing because '
        'of an earlier block, which is not read: the gate judges on every '
        'call, and Claude Code bounds its continuations itself', () {
      for (final active in [false, true]) {
        final turn = _adapter.readTurnEnd(
          _hookInput({'stop_hook_active': active}),
        );

        expect(turn.session, 'abc123');
        expect(turn.continued, isNull);
      }
    });

    test('is read without the fields the judgement does not need: the '
        'directory the agent works in and whether it is continuing', () {
      expect(
        _adapter
            .readTurnEnd(
              jsonEncode({'session_id': 'abc123', 'hook_event_name': 'Stop'}),
            )
            .session,
        'abc123',
      );
    });

    test('is malformed when it is not a JSON object', () {
      expect(
        () => _adapter.readTurnEnd(''),
        _malformed(startsWith('The hook input is not JSON')),
      );
      expect(
        () => _adapter.readTurnEnd('[]'),
        _malformed('The hook input is not a JSON object'),
      );
    });

    test('is malformed without a session identifier: nothing else says '
        'whose change is judged', () {
      expect(
        () => _adapter.readTurnEnd(_hookInputWithout('session_id')),
        _malformed('The hook input has no `session_id`'),
      );
      expect(
        () => _adapter.readTurnEnd(_hookInput({'session_id': ''})),
        _malformed('The hook input names an empty `session_id`'),
      );
      expect(
        () => _adapter.readTurnEnd(_hookInput({'session_id': 7})),
        _malformed('The hook input has a `session_id` that is not a text'),
      );
    });

    test('is malformed when it is the input of another event', () {
      expect(
        () => _adapter.readTurnEnd(
          _hookInput({'hook_event_name': 'PostToolUse'}),
        ),
        _malformed(
          'The hook input is the one of the event `PostToolUse`, and not of '
          '`Stop`',
        ),
      );
      expect(
        () => _adapter.readTurnEnd(_hookInputWithout('hook_event_name')),
        _malformed(
          'The hook input is the one of the event `null`, and not of `Stop`',
        ),
      );
    });
  });

  group('the agent adapter of Claude Code reads every hook input of the '
      'agent, and reads what they have in common in one way:', () {
    String input(Map<String, Object?> fields) => jsonEncode(fields);

    /// Why [read] refuses its input; null where it reads it.
    String? saidBy(void Function() read) {
      try {
        read();
      } on FormatException catch (exception) {
        return exception.message;
      }
      return null;
    }

    test('an input after a byte order mark is read as the input alone by '
        'each, and is malformed for the same reason where the input alone '
        'is: Windows PowerShell writes a mark before what it hands a '
        'program on standard input where the code page of the console is '
        'UTF-8, and decoding UTF-8 drops only the first', () {
      const mark = '\uFEFF';
      final started = _adapter.readSessionStart(
        mark +
            input({
              'session_id': 'abc123',
              'hook_event_name': 'SessionStart',
              'source': 'startup',
            }),
      );
      final turn = _adapter.readTurnEnd('$mark${_hookInput()}');
      final touches = _adapter.readFileTouches(
        mark +
            input({
              'session_id': 'abc123',
              'hook_event_name': 'PostToolUse',
              'tool_name': 'Write',
              'tool_input': {
                'file_path': '/work/project/lib/a.dart',
                'content': 'int a = 1;\n',
              },
            }),
      );

      expect((started.session, started.opens), ('abc123', true));
      expect(turn.session, 'abc123');
      expect(
        [for (final FileTouch(:session, :file) in touches) (session, file)],
        [('abc123', '/work/project/lib/a.dart')],
      );
      for (final malformed in ['{}', '[]', 'no JSON', '']) {
        for (final read in [
          _adapter.readSessionStart,
          _adapter.readTurnEnd,
          _adapter.readFileTouches,
        ]) {
          expect(
            saidBy(() => read('$mark$malformed')),
            saidBy(() => read(malformed)),
            reason: malformed,
          );
        }
      }
      expect(
        saidBy(() => _adapter.readTurnEnd('$mark{}')),
        'The hook input is the one of the event `null`, and not of `Stop`',
      );
    });

    test('an input that is no JSON object, names no session or is the one '
        'of another event is malformed for each, in the same words but for '
        'the event', () {
      for (final malformed in [
        'no JSON',
        '[]',
        input({'hook_event_name': '{event}'}),
        input({'hook_event_name': '{event}', 'session_id': ''}),
        input({'hook_event_name': '{event}', 'session_id': 7}),
        input({'hook_event_name': 'SessionEnd', 'session_id': 'abc123'}),
      ]) {
        final atStart = saidBy(
          () => _adapter.readSessionStart(
            malformed.replaceAll('{event}', 'SessionStart'),
          ),
        );
        final atTurnEnd = saidBy(
          () => _adapter.readTurnEnd(malformed.replaceAll('{event}', 'Stop')),
        );
        final afterEdit = saidBy(
          () => _adapter.readFileTouches(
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
