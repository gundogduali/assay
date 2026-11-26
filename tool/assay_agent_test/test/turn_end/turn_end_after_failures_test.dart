/// The turn end where something of the gate went wrong after it judged, or
/// before it could: a gate that judged and then could not write a baseline
/// file or its full report is answered by its verdict, and a mark of the
/// session that assay cannot use is taken again, once in a session.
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

const _fails = 'blocked_states/blocking_violations.result.json';

final _started = DateTime.utc(2026, 11, 24, 9);

/// The project, with [_session] observed from its start by [marker].
Future<String> _projectWithSession(FakeMarker marker) async {
  final root = temporaryDirectory();
  await observeSession(
    projectRoot: root,
    session: _session,
    by: SessionObserver.sessionStart,
    means: ObservationMeans(marker: marker, now: () => _started),
  );
  return root;
}

/// Answers the turn end of [_session] in the project at [root], with
/// [gate] and [marker], and records the answer.
Future<TurnEndAnswer> _answered(
  String root,
  GateProgram gate,
  ProjectMarker marker,
) async {
  final answer = await TurnEnd(
    projectRoot: root,
    marker: marker,
    gate: gate,
    setting: const ClaudeCodeAdapter().assaySetting,
    capabilities: const ClaudeCodeAdapter().capabilities,
    now: () => _started,
  ).answer(_session);
  answer.recordAnswered();
  return answer;
}

/// The mark the per-session store keeps of [_session] in [root].
SessionMark _markOf(String root) =>
    SessionObservation.of(SessionStore(root).read(_session))?.mark ??
    fail('The session has no mark.');

/// The usage error of a gate that refuses the mark at [mark], as assay
/// says it.
GateFinished _refusing(String root, String mark) => GateFinished(
  exitCode: 2,
  result: null,
  errors:
      'The file `${pathIn(root, mark)}` holds no mark that this version of '
      'assay reads: it is of version 2 of the format, not 3. Take the mark '
      'again with `assay mark`.\n\nUsage: assay gate [arguments]',
);

void main() {
  group('the turn end of a gate that judged and could not write all it '
      'writes', () {
    test('blocks by the verdict of the result it wrote, and tells the '
        'person what was not written by its warnings', () async {
      final root = await _projectWithSession(FakeMarker());
      const unwritten = 'assay could not write the baseline file `x`: denied.';
      final result = jsonObject(
        jsonDecode(FakeGate.finished(_fails, exitCode: 1).result ?? ''),
      )..['warnings'] = [unwritten];
      final gate = FakeGate(
        GateFinished(
          exitCode: 3,
          result: jsonEncode(result),
          errors: '$unwritten\nassay gate: FAIL',
        ),
      );

      final answer = await _answered(root, gate, FakeMarker());

      expect(answer.kind, TurnEndKind.block);
      expect(answer.toAgent, startsWith('assay gate: FAIL - scope: changed'));
      expect(answer.warnings, [unwritten]);
      expect(answer.toPerson, isEmpty);
    });

    test('tells the person what the gate said where its result has no '
        'warning', () async {
      final root = await _projectWithSession(FakeMarker());
      final failing = FakeGate.finished(_fails, exitCode: 1);
      final result = GateResult.parse(failing.result ?? '');
      expect(result.warnings, isEmpty, reason: 'the golden has no warning');
      final gate = FakeGate(
        GateFinished(
          exitCode: 3,
          result: failing.result,
          errors: 'assay could not write the full report to `x`: denied.',
        ),
      );

      final answer = await _answered(root, gate, FakeMarker());

      expect(answer.kind, TurnEndKind.block);
      expect(answer.toPerson, [
        'assay gate: judged, but not all of it was written - assay could '
            'not write the full report to `x`: denied.\n'
            'The agent was answered by the verdict of the gate all the same.',
      ]);
    });
  });

  group('the turn end where assay cannot use the mark of the session', () {
    test('takes the mark again once, says so to the person, and judges the '
        'change since the new mark at the next turn end', () async {
      final marker = FakeMarker(label: 'the first mark');
      final root = await _projectWithSession(marker);
      final refused = _markOf(root);
      final again = FakeMarker(label: 'the mark taken again');
      final gate = FakeGate(_refusing(root, refused.path));

      final answer = await _answered(root, gate, again);

      expect(answer.kind, TurnEndKind.couldNotRun);
      expect(answer.toAgent, isNull);
      expect(answer.toPerson, [
        allOf(
          startsWith(
            'assay gate: the mark of this session could not be used - The '
            'file `',
          ),
          endsWith(
            'A new mark was taken now, so what the session changed before '
            'this turn end was not judged; the next turn ends judge the '
            'change since it.',
          ),
        ),
      ]);
      final taken = _markOf(root);
      expect(taken.takenAgain, isTrue);
      expect(again.calls, [(out: pathIn(root, taken.path), crossFile: true)]);
      expect(FakeMarker.read(pathIn(root, taken.path))['label'], again.label);
      expect(
        SessionObservation.of(SessionStore(root).read(_session))?.firstObserved,
        _started,
      );

      gate.outcome = FakeGate.finished(_fails, exitCode: 1);
      final next = await _answered(root, gate, again);

      expect(next.kind, TurnEndKind.block);
      expect(gate.requests.last.mark, taken.path);
    });

    test('takes no mark again where the mark taken again is refused as '
        'well: the gate could not run', () async {
      final root = await _projectWithSession(FakeMarker());
      final gate = FakeGate(_refusing(root, _markOf(root).path));
      await _answered(root, gate, FakeMarker());
      final taken = _markOf(root);
      gate.outcome = _refusing(root, taken.path);
      final again = FakeMarker();

      final answer = await _answered(root, gate, again);

      expect(answer.kind, TurnEndKind.couldNotRun);
      expect(answer.toPerson, [
        startsWith('assay gate: COULD NOT RUN - The file `'),
      ]);
      expect(again.calls, isEmpty);
      expect(_markOf(root).path, taken.path);
    });

    test('takes no mark again for a usage error that does not name the '
        'mark', () async {
      final root = await _projectWithSession(FakeMarker());
      final again = FakeMarker();
      final gate = FakeGate(
        const GateFinished(
          exitCode: 2,
          result: null,
          errors: 'Could not find an option named "--since".',
        ),
      );

      final answer = await _answered(root, gate, again);

      expect(answer.kind, TurnEndKind.couldNotRun);
      expect(answer.toPerson, [
        startsWith('assay gate: COULD NOT RUN - Could not find an option'),
      ]);
      expect(again.calls, isEmpty);
    });

    test('could not run where no mark can be taken again', () async {
      final root = await _projectWithSession(FakeMarker());
      final refused = _markOf(root);
      final gate = FakeGate(_refusing(root, refused.path));

      final answer = await _answered(
        root,
        gate,
        FakeMarker(failure: const MarkFailure('`assay mark` failed')),
      );

      expect(answer.kind, TurnEndKind.couldNotRun);
      expect(answer.toPerson, [contains('`assay mark` failed')]);
      expect(_markOf(root).path, refused.path);
      expect(File(pathIn(root, refused.path)).existsSync(), isTrue);
    });
  });
}
