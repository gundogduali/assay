/// The three hooks of an agent in the plugin, with the agent adapter of
/// Claude Code or with one of the tests' own, and with the program assay
/// found, checked, marking and judging as each test says.
library;

import 'dart:convert';
import 'dart:io';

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

/// The setting of [_OtherAgent].
const _otherSetting = AssaySetting(
  variable: 'OTHER_AGENT_ASSAY_COMMAND',
  named: 'the variable `OTHER_AGENT_ASSAY_COMMAND`',
  place: 'the variable `OTHER_AGENT_ASSAY_COMMAND`',
);

/// An agent whose hooks are given the inputs of Claude Code, and answered
/// as Claude Code is, but whose hook after an edit tells of [touches],
/// whatever its input, and whose setting is [_otherSetting].
final class _OtherAgent implements AgentAdapter {
  const _OtherAgent([this.touches = const []]);

  /// The touches that every input of the hook after an edit tells of.
  final List<FileTouch> touches;

  static const _claudeCode = ClaudeCodeAdapter();

  @override
  SessionStart readSessionStart(String input) =>
      _claudeCode.readSessionStart(input);

  @override
  EndingTurn readTurnEnd(String input) => _claudeCode.readTurnEnd(input);

  @override
  List<FileTouch> readFileTouches(String input) => touches;

  @override
  AssaySetting get assaySetting => _otherSetting;

  @override
  String projectRootIn(
    Map<String, String> environment, {
    required String current,
  }) => current;

  @override
  AgentCapabilities get capabilities => _claudeCode.capabilities;

  @override
  HookAnswer answerTo(TurnEndAnswer answer) => _claudeCode.answerTo(answer);
}

/// A clock that is a second later at each call, and that fails once, at
/// the call after [failNext] is set.
final class _Clock {
  var _calls = 0;

  /// Whether the next call fails.
  bool failNext = false;

  DateTime call() {
    if (failNext) {
      failNext = false;
      throw StateError('the clock stopped');
    }
    return DateTime.utc(2026, 11, 27).add(Duration(seconds: _calls++));
  }
}

/// The hooks of a project at [root], with the program found as [find]
/// says and checked as [check] says, with [marker], and with a gate that
/// fails.
AgentHooks _hooks(
  String root, {
  AssayLocation Function(AssaySetting setting)? find,
  Future<AssayCheck> Function(List<String> command)? check,
  FakeMarker? marker,
}) => _hooksOf(
  root,
  means: _means(find: find, check: check, marker: marker),
);

/// The means of reaching assay, with the program found as [find] says and
/// checked as [check] says, with [marker], and with a gate that fails.
AssayMeans _means({
  AssayLocation Function(AssaySetting setting)? find,
  Future<AssayCheck> Function(List<String> command)? check,
  FakeMarker? marker,
}) => AssayMeans(
  find: find ?? (_) => FoundAssay(['assay'], foundBy: 'PATH'),
  check: check ?? (command) async => UsableAssay(command, version: '0.1.0-dev'),
  marker: (_) => marker ?? FakeMarker(),
  gate: (_) => FakeGate.finding('answers/block.result.json'),
);

/// The hooks of a project at [root], with [adapter], with [means], the
/// ones of [_means] unless given, and with [clock] as their clock.
AgentHooks _hooksOf(
  String root, {
  AgentAdapter adapter = const ClaudeCodeAdapter(),
  AssayMeans? means,
  _Clock? clock,
}) => AgentHooks(
  projectRoot: root,
  adapter: adapter,
  assay: means ?? _means(),
  now: clock?.call ?? DateTime.now,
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

  group('the hook after an edit that touched several files', () {
    test('records each touch in its order, and a later touch of a file it '
        'recorded records nothing', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a() => 1;\n');
      writeFile(root, 'lib/b.dart', 'int b() => 2;\n');
      final hooks = _hooksOf(
        root,
        adapter: _OtherAgent([
          FileTouch(
            session: _session,
            file: pathIn(root, 'lib/b.dart'),
            change: const TextReplaced(before: '1', after: '2'),
          ),
          const FileTouch(
            session: _session,
            file: 'lib/a.dart',
            change: FileWritten(existedBefore: false),
          ),
          const FileTouch(
            session: _session,
            file: 'lib/b.dart',
            change: FileRemoved(),
          ),
        ]),
        clock: _Clock(),
      );

      _expectNothing(await hooks.afterEdit('{}'));

      final ledger = SessionLedger.of(SessionStore(root).read(_session));
      final [a, b] = ledger.files;
      expect([a.path, b.path], ['lib/a.dart', 'lib/b.dart']);
      expect(
        b.before,
        isA<BeforeText>().having((it) => it.text, 'text', 'int b() => 1;\n'),
      );
      expect(a.before, isA<NoBeforeState>());
      expect(b.firstTouched.isBefore(a.firstTouched), isTrue);
    });

    test('logs a touch whose record fails, and records the others', () async {
      final root = temporaryDirectory();
      final clock = _Clock();
      final hooks = _hooksOf(
        root,
        adapter: const _OtherAgent([
          FileTouch(
            session: _session,
            file: 'lib/a.dart',
            change: FileWritten(existedBefore: false),
          ),
          FileTouch(
            session: _session,
            file: 'lib/b.dart',
            change: FileWritten(existedBefore: false),
          ),
        ]),
        clock: clock,
      );
      await hooks.sessionStart(_start);

      // The clock fails when the first touch is recorded at its time.
      clock.failNext = true;
      _expectNothing(await hooks.afterEdit('{}'));

      final ledger = SessionLedger.of(SessionStore(root).read(_session));
      expect(ledger.files.map((file) => file.path), ['lib/b.dart']);
      expect(
        HookLog(root).failuresOf(HookLog.afterEdit, since: DateTime.utc(2000)),
        1,
      );
    });

    test('takes the mark once where it cannot be taken, and logs it '
        'once', () async {
      final root = temporaryDirectory();
      final marker = FakeMarker(failure: const MarkFailure('no mark'));
      final hooks = _hooksOf(
        root,
        adapter: const _OtherAgent([
          FileTouch(
            session: _session,
            file: 'lib/a.dart',
            change: FileWritten(existedBefore: false),
          ),
          FileTouch(
            session: _session,
            file: 'lib/b.dart',
            change: FileWritten(existedBefore: false),
          ),
        ]),
        means: _means(marker: marker),
      );

      _expectNothing(await hooks.afterEdit('{}'));

      expect(marker.calls, hasLength(1));
      expect(
        SessionLedger.of(SessionStore(root).read(_session)).files,
        isEmpty,
      );
      expect(
        HookLog(root).failuresOf(HookLog.afterEdit, since: DateTime.utc(2000)),
        1,
      );
    });

    test('logs a failure with the session it was told of, so that the turn '
        'end that sees the session first tells it; a malformed input names '
        'no session', () async {
      final root = temporaryDirectory();
      final failing = FakeMarker(failure: const MarkFailure('no mark'));
      final hooks = _hooks(root, marker: failing);

      _expectNothing(await hooks.afterEdit(_written(pathIn(root, 'a.dart'))));
      _expectNothing(await hooks.afterEdit('no JSON'));
      _expectNothing(await _hooks(root, marker: failing).sessionStart(_start));

      final log = HookLog(root);
      final now = DateTime.now().add(const Duration(minutes: 1));
      expect(log.failuresOf(HookLog.afterEdit, since: DateTime.utc(2000)), 2);
      expect(
        log.failuresOf(HookLog.afterEdit, before: now, session: _session),
        1,
      );
      expect(
        log.failuresOf(HookLog.sessionStart, before: now, session: _session),
        1,
      );
    });
  });

  group('with an agent whose setting is another one', () {
    test('the program assay is looked for by that setting, and the person '
        'is told where to set it', () async {
      final root = temporaryDirectory();
      final looked = <AssaySetting>[];
      final hooks = _hooksOf(
        root,
        adapter: const _OtherAgent(),
        means: _means(
          find: (setting) {
            looked.add(setting);
            return findAssay(
              setting,
              environment: {
                'CLAUDE_PLUGIN_OPTION_ASSAY_COMMAND': 'dart /tools/assay.dill',
              },
              isProgram: (_) => false,
            );
          },
        ),
      );

      final outcome = await hooks.turnEnd(_stop);

      expect(looked, [same(_otherSetting)]);
      expect(jsonDecode(outcome.answer.out), {
        'systemMessage': allOf(
          contains('and the variable `OTHER_AGENT_ASSAY_COMMAND` is not set.'),
          contains(
            'set the command that runs it in the variable '
            '`OTHER_AGENT_ASSAY_COMMAND`.',
          ),
          isNot(contains('assay_command')),
          isNot(contains('settings')),
        ),
      });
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
        find: (_) => const AssayNotFound('assay is nowhere.'),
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

    test('the hooks at session start and after an edit log, with the '
        'session, a program that was found and could not be started, and '
        'nothing of one that was not found', () async {
      final root = temporaryDirectory();
      final now = DateTime.now().add(const Duration(minutes: 1));
      int failuresOf(String hook) =>
          HookLog(root).failuresOf(hook, before: now, session: _session);

      final notFound = _hooks(root, find: (_) => const AssayNotFound('no'));
      _expectNothing(await notFound.sessionStart(_start));
      _expectNothing(await notFound.afterEdit(_written('lib/a.dart')));
      final notStarted = _hooks(
        root,
        check: (_) async => const AssayNotStartable('`assay` is gone'),
      );
      _expectNothing(await notStarted.sessionStart(_start));
      _expectNothing(await notStarted.afterEdit(_written('lib/a.dart')));

      expect(failuresOf(HookLog.sessionStart), 1);
      expect(failuresOf(HookLog.afterEdit), 1);
      expect(
        File(pathIn(root, HookLog.path)).readAsStringSync(),
        contains('after-edit s-$_session: `assay` is gone\n'),
      );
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

    test('answers an input after a byte order mark as it answers the input '
        'alone, for each agent: `{}`, as Windows PowerShell hands it on, is '
        'not the input of the turn end', () async {
      for (final adapter in const [ClaudeCodeAdapter(), CodexAdapter()]) {
        Future<HookAnswer> answerTo(String input) async => (await _hooksOf(
          temporaryDirectory(),
          adapter: adapter,
        ).turnEnd(input)).answer;

        final marked = await answerTo('\uFEFF{}');
        final alone = await answerTo('{}');

        expect(
          (marked.exitCode, marked.out, marked.err),
          (alone.exitCode, alone.out, alone.err),
        );
        expect(jsonDecode(marked.out), {
          'systemMessage': startsWith(
            'assay gate: COULD NOT RUN - The hook input is the one of the '
            'event `null`, and not of `Stop`.',
          ),
        });
      }
    });
  });
}
