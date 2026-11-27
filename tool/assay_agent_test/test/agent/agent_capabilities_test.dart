/// The hook at turn end answers by what the agent adapter says its agent
/// can be answered with, with an adapter of the tests' own.
library;

import 'dart:convert';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/fake_gate.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';

String _input(Map<String, Object?> fields) =>
    jsonEncode({'session_id': 'session-1', ...fields});

final String _start = _input({
  'hook_event_name': 'SessionStart',
  'source': 'startup',
});

final String _stop = _input({'hook_event_name': 'Stop'});

/// An agent whose hooks are given the inputs of Claude Code, that can be
/// answered with [capabilities], and whose adapter keeps each answer of the
/// turn end it is to give its form, and answers nothing.
final class _AgentOf implements AgentAdapter {
  _AgentOf(this.capabilities);

  @override
  final AgentCapabilities capabilities;

  /// The answers of the turn end, in their order.
  final answers = <TurnEndAnswer>[];

  static const _claudeCode = ClaudeCodeAdapter();

  @override
  SessionStart readSessionStart(String input) =>
      _claudeCode.readSessionStart(input);

  @override
  EndingTurn readTurnEnd(String input) => _claudeCode.readTurnEnd(input);

  @override
  List<FileTouch> readFileTouches(String input) => const [];

  @override
  AssaySetting get assaySetting => _claudeCode.assaySetting;

  @override
  String projectRootIn(
    Map<String, String> environment, {
    required String current,
  }) => current;

  @override
  HookAnswer answerTo(TurnEndAnswer answer) {
    answers.add(answer);
    return .nothing;
  }
}

/// The hooks of a new project for [agent], with a gate that ends with
/// [exitCode] and the result in the file [golden] of `test/goldens/`, after
/// the session started.
Future<AgentHooks> _startedHooks(
  _AgentOf agent,
  String golden, {
  int exitCode = 0,
}) async {
  final hooks = AgentHooks(
    projectRoot: temporaryDirectory(),
    adapter: agent,
    assay: AssayMeans(
      find: (_) => FoundAssay(['assay'], foundBy: 'PATH'),
      check: (command) async => UsableAssay(command, version: '0.1.0-dev'),
      marker: (_) => FakeMarker(),
      gate: (_) => FakeGate.finding(golden, exitCode: exitCode),
    ),
  );
  await hooks.sessionStart(_start);
  return hooks;
}

/// Runs the hook at turn end [count] times in a row, each answer recorded
/// as out.
Future<void> _turnEnds(AgentHooks hooks, int count) async {
  for (var turn = 0; turn < count; turn++) {
    (await hooks.turnEnd(_stop)).recordAnswered();
  }
}

void main() {
  test('an agent that cannot be handed the news of a gate that passes is '
      'handed nothing, and the person is shown the news', () async {
    final agent = _AgentOf(const AgentCapabilities(handsNewsToAgent: false));
    final hooks = await _startedHooks(
      agent,
      'answers/pass_with_news.result.json',
    );

    await _turnEnds(hooks, 2);

    final [first, second] = agent.answers;
    expect(first.kind, TurnEndKind.passWithNews);
    expect(first.toAgent, isNull);
    expect(first.toPerson, [
      startsWith(
        'assay gate: PASS - scope: changed files - 0 blocking, 1 advisory, '
        '1 changed file\n',
      ),
    ]);
    expect(second.kind, TurnEndKind.silentPass);
  });

  test('an agent that allows eight blocks in a row with no state to compare '
      'is released at the ninth', () async {
    final agent = _AgentOf(
      const AgentCapabilities(
        handsNewsToAgent: true,
        blocksWithoutStateInARow: 8,
      ),
    );
    final hooks = await _startedHooks(
      agent,
      'blocked_states/no_change.result.json',
      exitCode: 1,
    );

    await _turnEnds(hooks, 9);

    expect(
      [for (final answer in agent.answers) answer.kind],
      [...List.filled(8, TurnEndKind.block), TurnEndKind.stillFailing],
    );
    expect(
      agent.answers.last.toPerson.first,
      contains('The agent was held at 8 turn ends in a row '),
    );
  });
}
