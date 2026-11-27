/// The turn end by what the agent can be answered with: the news of a gate
/// that passes shown to the person alone, for an agent that cannot be
/// handed it without being held, and a bound of the blocks in a row with no
/// state of the change to compare, for an agent that bounds none itself.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/fake_gate.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';
import '../support/json_values.dart';

const _session = 'session-1';

const _passesWithNews = 'answers/pass_with_news.result.json';
const _fails = 'blocked_states/blocking_violations.result.json';

/// The results of a gate that fails with no state of the change to
/// compare: one that names no change, and one that names a changed file
/// whose content is not known.
const _withoutState = [
  'blocked_states/no_change.result.json',
  'blocked_states/unread_file.result.json',
];

/// An agent that cannot be handed the news of a gate that passes, and that
/// allows eight blocks in a row with no state to compare.
const _noNewsAndBound = AgentCapabilities(
  handsNewsToAgent: false,
  blocksWithoutStateInARow: 8,
);

final _started = DateTime.utc(2026, 11, 24, 9);

/// The project, with [_session] observed from its start.
Future<String> _projectWithSession() async {
  final root = temporaryDirectory();
  await observeSession(
    projectRoot: root,
    session: _session,
    by: SessionObserver.sessionStart,
    means: ObservationMeans(marker: FakeMarker(), now: () => _started),
  );
  return root;
}

/// The turn end of the project at [root] with [gate], for an agent of
/// [capabilities].
TurnEnd _turnEnd(
  String root,
  GateProgram gate, {
  AgentCapabilities capabilities = _noNewsAndBound,
}) => TurnEnd(
  projectRoot: root,
  marker: FakeMarker(),
  gate: gate,
  setting: const ClaudeCodeAdapter().assaySetting,
  capabilities: capabilities,
  now: () => _started,
);

/// Answers the turn end of [_session] and records the answer, as an agent
/// adapter does once the answer is out; [continued] says whether a block
/// already continued the turn, where the agent says so.
Future<TurnEndAnswer> _answered(TurnEnd turnEnd, {bool? continued}) async {
  final answer = await turnEnd.answer(_session, continued: continued);
  answer.recordAnswered();
  return answer;
}

/// The kinds of the answers to the turn ends of one turn of [turnEnd]: the
/// first, which the person's prompt started, and [continuations] more, each
/// after the block before it continued the turn.
Future<List<TurnEndKind>> _turn(TurnEnd turnEnd, int continuations) async => [
  (await _answered(turnEnd, continued: false)).kind,
  for (var turn = 0; turn < continuations; turn++)
    (await _answered(turnEnd, continued: true)).kind,
];

/// The kinds of the answers to [count] turn ends in a row of [turnEnd].
Future<List<TurnEndKind>> _kindsOf(TurnEnd turnEnd, int count) async => [
  for (var turn = 0; turn < count; turn++) (await _answered(turnEnd)).kind,
];

/// What Claude Code's agent is handed at turn end in the state of
/// `pass_with_news`, as the answer golden of that state holds it, with the
/// path of the full report among the plugin's own reports.
String _handedToClaudeCode() {
  final answer = jsonObject(
    jsonDecode(
      File(
        pathIn(
          Directory.current.path,
          'test/goldens/answers/pass_with_news.answer.json',
        ),
      ).readAsStringSync(),
    ),
  );
  return jsonText(
    jsonObject(answer['hookSpecificOutput'])['additionalContext'],
  ).replaceAll('.dart_tool/assay/reports/', '.dart_tool/assay_agent/reports/');
}

void main() {
  group('the turn end of an agent that cannot be handed the news of a gate '
      'that passes', () {
    test('shows the news to the person alone, as the message the agent '
        'would have been handed, and passes in silence after', () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_passesWithNews),
      );

      final first = await _answered(turnEnd);
      final second = await _answered(turnEnd);

      expect(first.kind, TurnEndKind.passWithNews);
      expect(first.toAgent, isNull);
      expect(first.toPerson, [_handedToClaudeCode()]);
      expect(first.toPerson.single.length, lessThanOrEqualTo(1500));
      expect(
        first.toPerson.single,
        endsWith(
          '\nFull report: '
          '.dart_tool/assay_agent/reports/gate-changed-s-abc123.txt',
        ),
      );
      expect(second.kind, TurnEndKind.silentPass);
      expect(second.toAgent, isNull);
      expect(second.toPerson, isEmpty);
    });

    test('shows the news first, before what else the person is told', () async {
      final turnEnd = _turnEnd(
        temporaryDirectory(),
        FakeGate.finding(_passesWithNews),
      );

      final answer = await _answered(turnEnd);

      expect(answer.toPerson, [
        _handedToClaudeCode(),
        startsWith('assay gate: this session was first seen at '),
      ]);
    });

    test('still blocks with the message where the gate fails', () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_fails, exitCode: 1),
      );

      final answer = await _answered(turnEnd);

      expect(answer.kind, TurnEndKind.block);
      expect(answer.toAgent, startsWith('assay gate: FAIL - scope: changed'));
      expect(answer.toPerson, isEmpty);
    });
  });

  group('the turn end of an agent that allows eight blocks in a row with no '
      'state of the change to compare', () {
    for (final golden in _withoutState) {
      test('blocks at eight turn ends in a row with the result $golden, '
          'and releases the agent at the ninth and after, with the notice '
          'to the person', () async {
        final turnEnd = _turnEnd(
          await _projectWithSession(),
          FakeGate.finding(golden, exitCode: 1),
        );

        final blocks = await _kindsOf(turnEnd, 8);
        final ninth = await _answered(turnEnd);
        final tenth = await _answered(turnEnd);

        expect(blocks, List.filled(8, TurnEndKind.block));
        expect(ninth.kind, TurnEndKind.stillFailing);
        expect(ninth.toAgent, isNull);
        expect(ninth.toPerson, [
          'assay gate: STILL FAILING - 3 blocking, 0 advisory, 1 '
              'whole-project result, 2 changed files\n'
              'The agent was held at 8 turn ends in a row whose change could '
              'not be compared with the last one, as the gate did not say '
              'what the change holds, and was not held again.\n'
              'Full report: .dart_tool/assay/reports/gate-changed-s-s1.txt',
        ]);
        expect(tenth.kind, TurnEndKind.stillFailing);
      });
    }

    test('starts the count again after a gate that passes', () async {
      final gate = FakeGate.finding(_withoutState.first, exitCode: 1);
      final turnEnd = _turnEnd(await _projectWithSession(), gate);
      await _kindsOf(turnEnd, 5);

      gate.outcome = FakeGate.finished(_passesWithNews);
      await _answered(turnEnd);
      gate.outcome = FakeGate.finished(_withoutState.first, exitCode: 1);

      expect(await _kindsOf(turnEnd, 8), List.filled(8, TurnEndKind.block));
      expect((await _answered(turnEnd)).kind, TurnEndKind.stillFailing);
    });

    test('starts the count again after a block with a state', () async {
      final gate = FakeGate.finding(_withoutState.last, exitCode: 1);
      final turnEnd = _turnEnd(await _projectWithSession(), gate);
      await _kindsOf(turnEnd, 5);

      gate.outcome = FakeGate.finished(_fails, exitCode: 1);
      final withState = await _answered(turnEnd);
      gate.outcome = FakeGate.finished(_withoutState.last, exitCode: 1);

      expect(withState.kind, TurnEndKind.block);
      expect(await _kindsOf(turnEnd, 8), List.filled(8, TurnEndKind.block));
      expect((await _answered(turnEnd)).kind, TurnEndKind.stillFailing);
    });

    test('does not start the count again at a turn end where the gate could '
        'not run', () async {
      final gate = FakeGate.finding(_withoutState.first, exitCode: 1);
      final turnEnd = _turnEnd(await _projectWithSession(), gate);
      await _kindsOf(turnEnd, 5);

      gate.outcome = const GateFinished(exitCode: 3, result: null);
      final couldNotRun = await _answered(turnEnd);
      gate.outcome = FakeGate.finished(_withoutState.first, exitCode: 1);

      expect(couldNotRun.kind, TurnEndKind.couldNotRun);
      expect(await _kindsOf(turnEnd, 3), List.filled(3, TurnEndKind.block));
      expect((await _answered(turnEnd)).kind, TurnEndKind.stillFailing);
    });

    test('counts only the turn ends whose answer got out', () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_withoutState.first, exitCode: 1),
      );
      await _kindsOf(turnEnd, 7);

      final notOut = await turnEnd.answer(_session);

      expect(notOut.kind, TurnEndKind.block);
      expect((await _answered(turnEnd)).kind, TurnEndKind.block);
      expect((await _answered(turnEnd)).kind, TurnEndKind.stillFailing);
    });
  });

  group('the turn end of an agent that allows eight blocks in a row with no '
      'state to compare and says whether a block continued the turn', () {
    test('bounds the blocks of one turn: eight blocks and a release in a '
        'turn, and a block at the first turn end of the next, which the '
        "person's prompt started", () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_withoutState.last, exitCode: 1),
      );

      final first = await _turn(turnEnd, 9);
      final second = await _turn(turnEnd, 8);

      expect(first, [
        ...List.filled(8, TurnEndKind.block),
        TurnEndKind.stillFailing,
        TurnEndKind.stillFailing,
      ]);
      expect(second, [
        ...List.filled(8, TurnEndKind.block),
        TurnEndKind.stillFailing,
      ]);
    });

    test('counts on across the turn ends that a block continued', () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_withoutState.first, exitCode: 1),
      );
      await _turn(turnEnd, 4);

      expect(await _kindsOf(turnEnd, 3), List.filled(3, TurnEndKind.block));
      expect((await _answered(turnEnd)).kind, TurnEndKind.stillFailing);
    });
  });

  group('the turn end of an agent that says whether a block continued the '
      'turn, in the state the agent was last blocked in', () {
    test('releases the agent at the turn end that the block continued, as '
        'for every agent, and at the first turn end of a later turn', () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_fails, exitCode: 1),
      );

      expect(await _turn(turnEnd, 1), [
        TurnEndKind.block,
        TurnEndKind.stillFailing,
      ]);
      expect(await _turn(turnEnd, 0), [TurnEndKind.stillFailing]);
    });

    test('blocks again once at the first turn end of a later turn where no '
        'turn end of the turn the block was to continue followed it, as '
        'where another hook ended that turn: the agent may not have been '
        'handed the message', () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_fails, exitCode: 1),
      );

      final kinds = [
        ...await _turn(turnEnd, 0),
        ...await _turn(turnEnd, 0),
        ...await _turn(turnEnd, 0),
      ];
      final again = await _answered(turnEnd, continued: false);

      expect(kinds, [
        TurnEndKind.block,
        TurnEndKind.block,
        TurnEndKind.stillFailing,
      ]);
      expect(again.kind, TurnEndKind.stillFailing);
      expect(again.toPerson, [
        startsWith(
          'assay gate: STILL FAILING - 3 blocking, 0 advisory, 1 '
          'whole-project result, 2 changed files\n'
          'The agent stopped without changing anything since it was last '
          'told what fails',
        ),
      ]);
    });

    test('that blocked again releases the agent at the turn end the block '
        'continued', () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_fails, exitCode: 1),
      );
      await _turn(turnEnd, 0);

      expect(await _turn(turnEnd, 1), [
        TurnEndKind.block,
        TurnEndKind.stillFailing,
      ]);
    });

    test('blocks again in a state of its own after a pass, whatever the turn '
        'it is in', () async {
      final gate = FakeGate.finding(_fails, exitCode: 1);
      final turnEnd = _turnEnd(await _projectWithSession(), gate);
      await _turn(turnEnd, 1);

      gate.outcome = FakeGate.finished(_passesWithNews);
      await _answered(turnEnd, continued: false);
      gate.outcome = FakeGate.finished(_fails, exitCode: 1);

      expect(await _turn(turnEnd, 1), [
        TurnEndKind.block,
        TurnEndKind.stillFailing,
      ]);
    });
  });

  group("the turn end with Claude Code's capabilities", () {
    const claudeCode = ClaudeCodeAdapter();

    test('hands the news of a gate that passes to the agent', () async {
      final answer = await _answered(
        _turnEnd(
          await _projectWithSession(),
          FakeGate.finding(_passesWithNews),
          capabilities: claudeCode.capabilities,
        ),
      );

      expect(answer.kind, TurnEndKind.passWithNews);
      expect(answer.toAgent, _handedToClaudeCode());
      expect(answer.toPerson, isEmpty);
    });

    test('blocks at every turn end with no state of the change to compare, '
        'as Claude Code bounds such blocks itself', () async {
      final turnEnd = _turnEnd(
        await _projectWithSession(),
        FakeGate.finding(_withoutState.last, exitCode: 1),
        capabilities: claudeCode.capabilities,
      );

      expect(await _kindsOf(turnEnd, 12), List.filled(12, TurnEndKind.block));
    });

    test("keeps nothing in the per-session store of Claude Code's sessions "
        'but what it kept before', () async {
      final root = await _projectWithSession();
      final turnEnd = _turnEnd(
        root,
        FakeGate.finding(_fails, exitCode: 1),
        capabilities: claudeCode.capabilities,
      );

      await _answered(turnEnd);

      final kept = SessionStore(root).read(_session);
      expect(kept['blockedState'], isA<String>());
      expect(kept['blocksWithoutState'], isNull);
      expect(kept['heldInBlockedState'], isNull);
    });
  });
}
