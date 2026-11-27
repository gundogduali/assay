/// How long the hook at turn end of Codex holds the agent, by the turns of
/// Codex: its input says by `stop_hook_active` whether a block already
/// continued the turn, false at the first turn end of a turn, which the
/// person's prompt started. The inputs are faked from Codex's hook schemas
/// at the tag the fakes follow, and each answer is read as strictly as
/// Codex reads it.
library;

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/codex_protocol.dart';
import '../support/fake_gate.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';

/// A result of a gate that fails with no state of the change to compare:
/// it names a changed file whose content is not known.
const _withoutState = 'blocked_states/unread_file.result.json';

/// A result of a gate that fails in a state.
const _fails = 'blocked_states/blocking_violations.result.json';

/// The hooks of a new project for Codex, with a gate that fails with the
/// result in the file [golden] of `test/goldens/`, after the session of the
/// inputs started.
Future<AgentHooks> _startedHooks(String golden) async {
  final hooks = AgentHooks(
    projectRoot: temporaryDirectory(),
    adapter: const CodexAdapter(),
    assay: AssayMeans(
      find: (_) => FoundAssay(['assay'], foundBy: 'PATH'),
      check: (command) async => UsableAssay(command, version: '0.1.0-dev'),
      marker: (_) => FakeMarker(),
      gate: (_) => FakeGate.finding(golden, exitCode: 1),
    ),
  );
  await hooks.sessionStart(codexSessionStartInput('startup'));
  return hooks;
}

/// What Codex makes of the answer at each turn end of one turn: the
/// first, and [continuations] more, each after Codex continued the turn.
/// Each answer is recorded as out.
Future<List<CodexStopOutput>> _turn(
  AgentHooks hooks,
  int continuations,
) async => [
  for (var stop = 0; stop <= continuations; stop++)
    await _stop(hooks, continued: stop > 0),
];

Future<CodexStopOutput> _stop(
  AgentHooks hooks, {
  required bool continued,
}) async {
  final outcome = await hooks.turnEnd(
    codexStopInput({'stop_hook_active': continued}),
  );
  outcome.recordAnswered();
  expect(outcome.answer.exitCode, 0);
  return readCodexStopOutput(outcome.answer.out);
}

/// Whether Codex continued the turn at each of [stops].
List<bool> _blocks(List<CodexStopOutput> stops) => [
  for (final stop in stops) stop.blocks,
];

void main() {
  group('the hook at turn end of Codex, as of $codexTag,', () {
    test('with no state to compare, holds the agent at eight turn ends of a '
        'turn and lets it go at the ninth, and holds it again at the first '
        'turn end of the next turn', () async {
      final hooks = await _startedHooks(_withoutState);

      final first = await _turn(hooks, 9);
      final second = await _turn(hooks, 0);

      expect(_blocks(first), [...List.filled(8, true), false, false]);
      expect(
        first[8].shown,
        contains('The agent was held at 8 turn ends in a row '),
      );
      expect(_blocks(second), [true]);
    });

    test('in the state it held the agent in, lets it go at the turn end of '
        'the turn the block continued', () async {
      final hooks = await _startedHooks(_fails);

      final turn = await _turn(hooks, 1);

      expect(_blocks(turn), [true, false]);
      expect(turn.last.shown, startsWith('assay gate: STILL FAILING - '));
    });

    test('in the state it held the agent in, holds it again once at the '
        'first turn end of a later turn where no turn end followed the '
        'block in the turn it was to continue: the agent may not have been '
        'handed the message', () async {
      final hooks = await _startedHooks(_fails);

      final stops = [
        ...await _turn(hooks, 0),
        ...await _turn(hooks, 0),
        ...await _turn(hooks, 0),
      ];

      expect(_blocks(stops), [true, true, false]);
      expect(stops[1].reason, stops[0].reason);
      expect(stops[2].shown, startsWith('assay gate: STILL FAILING - '));
    });
  });
}
