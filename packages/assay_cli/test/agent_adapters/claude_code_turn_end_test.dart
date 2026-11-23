/// The agent adapter of Claude Code at turn end, in memory: the hook input
/// and a gate result built by hand in, standard output, standard error and
/// an exit code out.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_values.dart';
import '../support/violations.dart';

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

/// A gate result that fails on a blocking violation in a changed file.
AssayResult _failing() => decideGate(
  InputParts(
    files: [judged('lib/a.dart')],
    changedFiles: ['lib/a.dart'],
    violations: [violationIn('lib/a.dart')],
  ).input,
).result;

/// A gate result that passes with an advisory violation in a changed file,
/// which [delivered] says was handed over before, or was not.
AssayResult _passing({bool delivered = false}) {
  final input = InputParts(
    files: [judged('lib/a.dart')],
    changedFiles: ['lib/a.dart'],
    violations: [advisoryIn('lib/a.dart')],
  ).input;
  if (!delivered) return decideGate(input).result;
  return decideGate(
    InputParts(
      files: [judged('lib/a.dart')],
      changedFiles: ['lib/a.dart'],
      violations: [advisoryIn('lib/a.dart')],
      delivered: decideGate(input).delivered,
    ).input,
  ).result;
}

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
          'Full report: .dart_tool/assay/reports/gate-changed-s-abc123.txt';

      final answer = _adapter.released(notice);

      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer), {'systemMessage': notice});
    });

    test('to a gate that fails: exit code 0 and a JSON object that blocks '
        'the stop with the message as its reason, so that the agent does '
        'not stop and sees the message', () {
      final result = _failing();

      final answer = _adapter.answerTo(result);

      expect(result.verdict, Verdict.fail);
      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer), {
        'decision': 'block',
        'reason': result.gate?.message.text,
      });
      expect(
        _jsonOf(answer)['reason'],
        allOf(
          startsWith('assay gate: FAIL - scope: changed files - 1 blocking'),
          contains('lib/a.dart'),
          contains('avoid_dynamic'),
        ),
      );
    });

    test('to a gate that passes with something new to hand over: exit '
        'code 0 and a JSON object that carries the message as additional '
        'context of the event, so that the agent sees it and goes on for '
        'one round', () {
      final result = _passing();

      final answer = _adapter.answerTo(result);

      expect(result.verdict, Verdict.pass);
      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer), {
        'hookSpecificOutput': {
          'hookEventName': 'Stop',
          'additionalContext': result.gate?.message.text,
        },
      });
      expect(
        result.gate?.message.text,
        allOf(
          startsWith('assay gate: PASS - scope: changed files - 0 blocking'),
          contains('max_function_length'),
        ),
      );
    });

    test('to a gate that passes with nothing new: exit code 0 and no '
        'output, so that the agent stops', () {
      final result = _passing(delivered: true);

      final answer = _adapter.answerTo(result);

      expect(result.verdict, Verdict.pass);
      expect(result.gate?.message.deliver, isFalse);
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

      final answer = _adapter.couldNotRun(toPerson);

      expect(answer.exitCode, 0);
      expect(_jsonOf(answer), {'systemMessage': toPerson});
      // For whoever starts the hook by hand, and for the debug log of the
      // agent: it shows neither to the agent.
      expect(answer.err, '$toPerson\n');
    });

    test('with something to tell the person besides: the same answer to '
        'the agent, and the message for the person in the same JSON '
        'object', () {
      const toPerson = 'assay gate: this session was first seen late.';
      final failing = _failing();
      final passing = _passing();

      final block = _adapter.answerTo(failing, toPerson: toPerson);
      final handOver = _adapter.answerTo(passing, toPerson: toPerson);

      expect(_jsonOf(block), {
        ..._jsonOf(_adapter.answerTo(failing)),
        'systemMessage': toPerson,
      });
      expect(_jsonOf(block), containsPair('decision', 'block'));
      expect(_jsonOf(handOver), {
        ..._jsonOf(_adapter.answerTo(passing)),
        'systemMessage': toPerson,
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
        _passing(delivered: true),
        toPerson: 'assay gate: this session was first seen late.',
      );

      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer), {
        'systemMessage': 'assay gate: this session was first seen late.',
      });
    });

    test('to a configuration error: it is a gate that fails, so the agent '
        'is blocked with the error, its file and its key as the message', () {
      final result = decideGate(
        const InputParts(
          analysisConfigurationErrors: [configurationError],
        ).input,
      ).result;

      final answer = _adapter.answerTo(result);

      expect(answer.exitCode, 0);
      expect(answer.err, isEmpty);
      expect(_jsonOf(answer).keys, ['decision', 'reason']);
      expect(_jsonOf(answer), containsPair('decision', 'block'));
      expect(
        _jsonOf(answer)['reason'],
        allOf(
          startsWith('assay gate: FAIL'),
          contains('analysis_options.yaml'),
          contains('assay.rules.avoid_dynamic.max'),
          contains(
            'The rule `avoid_dynamic` has no rule parameter named `max`.',
          ),
        ),
      );
    });

    test('within the budget of about 8,000 characters, and so within the '
        'cap of 10,000 that the protocol puts on additional context, for '
        'both answers', () {
      const files = ['lib/a.dart', 'lib/b.dart'];
      List<ResultViolation> many({required bool blocking}) => [
        for (var index = 0; index < 600; index++)
          if (blocking)
            violationIn(files[index % 2], line: index + 1)
          else
            advisoryIn(files[index % 2], line: index + 1),
      ];
      AssayResult resultOf(List<ResultViolation> violations) => decideGate(
        InputParts(
          files: files.map(judged).toList(),
          changedFiles: files,
          violations: violations,
        ).input,
      ).result;

      final block = _jsonOf(_adapter.answerTo(resultOf(many(blocking: true))));
      final handOver = _jsonOf(
        _adapter.answerTo(resultOf(many(blocking: false))),
      );

      final reason = jsonText(block['reason']);
      final context = jsonText(
        jsonObject(handOver['hookSpecificOutput'])['additionalContext'],
      );
      for (final text in [reason, context]) {
        expect(text, contains('more in the full report'));
        expect(text.length, lessThanOrEqualTo(8000));
        expect(text.length, greaterThan(7000));
      }
    });

    test('with a message that holds quotes, line breaks and characters '
        'outside ASCII as one JSON object on one line, in which the line '
        'break and the tab of the message of a violation are shown and '
        'start no line of the message of the gate', () {
      const message = 'Do not write "dynamic" here:\n\tça va — 日本語 \\ done.';
      final result = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [
            violationIn('lib/a.dart', of: const Reported(message: message)),
          ],
        ).input,
      ).result;

      final answer = _adapter.answerTo(result);

      expect(
        _jsonOf(answer)['reason'],
        contains(
          'lib/a.dart\n'
          r'  12:9 avoid_dynamic: Do not write "dynamic" here:\n\tça va — 日本語 '
          r'\ done.'
          '\n',
        ),
      );
    });
  });

  group("what Claude Code's hook input at turn end says", () {
    test('the session whose turn ends', () {
      final turnEnd = _adapter.readTurnEnd(_hookInput());

      expect(turnEnd.session, 'abc123');
    });

    test('the same whether or not the agent is already continuing because '
        'of an earlier block: the gate judges on every call', () {
      final turnEnd = _adapter.readTurnEnd(
        _hookInput({'stop_hook_active': true}),
      );

      expect(turnEnd.session, 'abc123');
    });

    test('is read without the fields the judgement does not need: the '
        'directory the agent works in and whether it is continuing', () {
      final turnEnd = _adapter.readTurnEnd(
        jsonEncode({'session_id': 'abc123', 'hook_event_name': 'Stop'}),
      );

      expect(turnEnd.session, 'abc123');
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
}
