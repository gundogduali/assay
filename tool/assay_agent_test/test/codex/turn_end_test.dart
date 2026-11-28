/// The agent adapter of Codex at turn end, in memory: the hook input and
/// an answer of the turn end built by hand in, standard output, standard
/// error and an exit code out, each answer read as strictly as Codex reads
/// it at the tag the fakes follow.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/codex_protocol.dart';

const _adapter = CodexAdapter();

/// The same input as [codexStopInput] without the field named [field].
String _hookInputWithout(String field) => jsonEncode(
  (jsonDecode(codexStopInput()) as Map<String, Object?>)..remove(field),
);

/// Matches the [FormatException] of an input that is not a turn-end input,
/// whose message [message] matches.
Matcher _malformed(Object message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', message),
);

/// What [answer] holds on standard output, which ended with 0, read as the
/// one JSON object a hook of Codex at turn end may print there, and as
/// strictly as Codex reads it.
Map<String, Object?> _jsonOf(HookAnswer answer) {
  expect(answer.exitCode, 0);
  readCodexStopOutput(answer.out);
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
  group('what the agent adapter of Codex answers at turn end, as of '
      '$codexTag,', () {
    test('to a gate that fails: a JSON object that blocks the stop with the '
        'message as its reason, which Codex hands the agent as the prompt '
        'of a continuation of the turn', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.block, toAgent: _message),
      );

      expect(_jsonOf(answer), {'decision': 'block', 'reason': _message});
      expect(readCodexStopOutput(answer.out).reason, _message);
      expect(answer.err, isEmpty);
    });

    test('to a gate that passes with something new: a JSON object that '
        'shows the news to the person and hands the agent nothing, so that '
        'it stops', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.passWithNews, toPerson: [_news, _late]),
      );

      expect(_jsonOf(answer), {'systemMessage': '$_news\n$_late'});
      expect(readCodexStopOutput(answer.out).blocks, isFalse);
      expect(answer.err, isEmpty);
    });

    test('never a field Codex refuses at turn end, also for a pass that '
        'carries a message for an agent that takes one', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(
          TurnEndKind.passWithNews,
          toAgent: _news,
          toPerson: [_late],
        ),
      );

      expect(_jsonOf(answer), {'systemMessage': _late});
    });

    test('to a gate that passes with nothing new: no output, so that the '
        'agent stops', () {
      final answer = _adapter.answerTo(TurnEndAnswer(TurnEndKind.silentPass));

      expect(answer.exitCode, 0);
      expect(answer.out, isEmpty);
      expect(answer.err, isEmpty);
      expect(readCodexStopOutput(answer.out).blocks, isFalse);
    });

    test('to a gate that passes with nothing new and something to tell the '
        'person: the notice for the person alone', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.silentPass, toPerson: [_late]),
      );

      expect(_jsonOf(answer), {'systemMessage': _late});
      expect(answer.err, isEmpty);
    });

    test('when the agent is released from a gate that still fails: a JSON '
        'object that holds the notice for the person and nothing else', () {
      const notice =
          'assay gate: STILL FAILING - 1 blocking, 0 advisory, 1 changed '
          'file\n'
          'The agent stopped without changing anything.\n'
          'Full report: .dart_tool/assay_agent/reports/gate-changed-s-a.txt';

      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.stillFailing, toPerson: [notice]),
      );

      expect(_jsonOf(answer), {'systemMessage': notice});
      expect(answer.err, isEmpty);
    });

    test('when the gate could not run: the notice for the person in a JSON '
        'object, and on standard error for whoever starts the hook by '
        'hand', () {
      const toPerson =
          'assay gate: COULD NOT RUN - The standard analysis command did '
          'not end within 300 seconds and was stopped.\n'
          'The change of this turn was not judged.';

      final answer = _adapter.answerTo(
        TurnEndAnswer(TurnEndKind.couldNotRun, toPerson: [toPerson]),
      );

      expect(_jsonOf(answer), {'systemMessage': toPerson});
      expect(answer.err, '$toPerson\n');
    });

    test('when the gate could not run and the person was told so before in '
        'the session: nothing at all', () {
      final answer = _adapter.answerTo(TurnEndAnswer(TurnEndKind.couldNotRun));

      expect(answer.exitCode, 0);
      expect(answer.out, isEmpty);
      expect(answer.err, isEmpty);
    });

    test('with something to tell the person beside a block: the notices in '
        'the same JSON object, one to a line', () {
      final answer = _adapter.answerTo(
        TurnEndAnswer(
          TurnEndKind.block,
          toAgent: _message,
          toPerson: [_late, 'second'],
        ),
      );

      expect(_jsonOf(answer), {
        'decision': 'block',
        'reason': _message,
        'systemMessage': '$_late\nsecond',
      });
      expect(answer.err, isEmpty);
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

    test('where the plugin was asked to end: nothing, with the exit code of '
        'a program that the signal ended, which is never 2', () {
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

  group("what Codex's hook input at turn end says, as of $codexTag,", () {
    test('the session whose turn ends, and that no block continued the turn '
        "yet: the first turn end of a turn, which the person's prompt "
        'started', () {
      final turn = _adapter.readTurnEnd(codexStopInput());

      expect(turn.session, codexSession);
      expect(turn.continued, isFalse);
    });

    test('that Codex already continued the turn because of an earlier '
        'block, by `stop_hook_active`', () {
      final turn = _adapter.readTurnEnd(
        codexStopInput({'stop_hook_active': true}),
      );

      expect(turn.session, codexSession);
      expect(turn.continued, isTrue);
    });

    test('is read without the fields the judgement does not need, with no '
        'transcript and no last message, and with a field it does not '
        'know', () {
      final least = _adapter.readTurnEnd(
        jsonEncode({'session_id': codexSession, 'hook_event_name': 'Stop'}),
      );
      final more = _adapter.readTurnEnd(
        codexStopInput({
          'transcript_path': null,
          'last_assistant_message': null,
          'a_field_of_a_later_version': [1, 2],
        }),
      );

      expect([least.session, more.session], [codexSession, codexSession]);
      expect([least.continued, more.continued], [null, isFalse]);
    });

    test('says nothing of a continuation where `stop_hook_active` is no '
        'boolean', () {
      for (final active in [null, 'true', 1]) {
        expect(
          _adapter
              .readTurnEnd(codexStopInput({'stop_hook_active': active}))
              .continued,
          isNull,
          reason: '$active',
        );
      }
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
        () => _adapter.readTurnEnd(codexStopInput({'session_id': ''})),
        _malformed('The hook input names an empty `session_id`'),
      );
      expect(
        () => _adapter.readTurnEnd(codexStopInput({'session_id': 7})),
        _malformed('The hook input has a `session_id` that is not a text'),
      );
    });

    test('is malformed when it is the input of another event', () {
      expect(
        () => _adapter.readTurnEnd(
          codexStopInput({'hook_event_name': 'SubagentStop'}),
        ),
        _malformed(
          'The hook input is the one of the event `SubagentStop`, and not of '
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

  group('the agent adapter of Codex reads every hook input of the agent, '
      'and reads what they have in common in one way:', () {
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
        '$mark${codexSessionStartInput('startup')}',
      );
      final turn = _adapter.readTurnEnd('$mark${codexStopInput()}');
      final touches = _adapter.readFileTouches(
        '$mark${codexPatchInput('*** Begin Patch\n'
        '*** Add File: lib/new.dart\n'
        '+int n = 1;\n'
        '*** End Patch\n')}',
      );

      expect((started.session, started.opens), (codexSession, true));
      expect((turn.session, turn.continued), (codexSession, false));
      expect(
        [for (final FileTouch(:session, :file) in touches) (session, file)],
        [(codexSession, 'lib/new.dart')],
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
        input({'hook_event_name': 'SessionEnd', 'session_id': codexSession}),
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

  group('the strict reading of an answer at turn end refuses what Codex '
      'refuses:', () {
    for (final (what, out) in [
      ('plain text', 'assay gate: PASS\n'),
      ('two lines', '{"systemMessage":"a"}\n{"systemMessage":"b"}\n'),
      (
        'additional context',
        '{"hookSpecificOutput":{"hookEventName":"Stop",'
            '"additionalContext":"news"}}\n',
      ),
      ('a decision other than block', '{"decision":"approve","reason":"r"}\n'),
      ('a block with an empty reason', '{"decision":"block","reason":" "}\n'),
      ('a block with no reason', '{"decision":"block"}\n'),
      ('a message that is no text', '{"systemMessage":1}\n'),
    ]) {
      test(what, () {
        expect(() => readCodexStopOutput(out), throwsA(isA<TestFailure>()));
      });
    }
  });
}
