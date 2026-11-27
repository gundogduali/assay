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
const _failsOtherwise = 'blocked_states/compile_error_and_deleted.result.json';
const _passesWithNews = 'answers/pass_with_news.result.json';
const _passesWithSuppression = 'messages/pass_with_news.result.json';
const _failsWithSuppressions = 'messages/new_suppressions.result.json';
const _passesWithCoverageIgnores = 'messages/new_coverage_ignores.result.json';

/// The result of [golden] with every new suppression in it as one without
/// a justification, as a gate passes it in a project that asks for none.
String _unjustified(String golden) {
  final result = jsonObject(jsonDecode(_resultOf(golden)));
  for (final suppression in jsonList(result['newSuppressions'] ?? const [])) {
    jsonObject(suppression)['justified'] = false;
  }
  return jsonEncode(result);
}

String _resultOf(String golden) => FakeGate.finished(golden).result ?? '';

/// The result of [golden] without its new coverage-ignore comments, as the
/// gate gives it once they are deleted.
String _withoutCoverageIgnores(String golden) {
  final result = jsonObject(jsonDecode(_resultOf(golden)));
  result['newCoverageIgnores'] = <Object?>[];
  jsonObject(result['summary'])['newCoverageIgnores'] = 0;
  return jsonEncode(result);
}

final _started = DateTime.utc(2026, 11, 24, 9);

/// A marker that writes a mark of a project that is in no repository, in
/// the one field of the mark that the plugin reads.
final class _NoRepositoryMarker implements ProjectMarker {
  @override
  Future<void> mark({
    required String projectRoot,
    required String out,
    required bool crossFile,
  }) async => File(out).writeAsStringSync(jsonEncode({'repository': false}));
}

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

TurnEnd _turnEnd(
  String root,
  GateProgram gate, {
  ProjectMarker? marker,
  AssaySetting? setting,
}) => TurnEnd(
  projectRoot: root,
  marker: marker ?? FakeMarker(),
  gate: gate,
  setting: setting ?? const ClaudeCodeAdapter().assaySetting,
  capabilities: const ClaudeCodeAdapter().capabilities,
  now: () => _started,
);

/// Answers the turn end of [_session] and records the answer, as an agent
/// adapter does once the answer is out.
Future<TurnEndAnswer> _answered(TurnEnd turnEnd) async {
  final answer = await turnEnd.answer(_session);
  answer.recordAnswered();
  return answer;
}

void main() {
  group('the turn end', () {
    test('blocks with the message where the gate fails', () async {
      final root = await _projectWithSession();
      final gate = FakeGate.finding(_fails, exitCode: 1);

      final answer = await _answered(_turnEnd(root, gate));

      expect(answer.kind, TurnEndKind.block);
      expect(answer.toAgent, startsWith('assay gate: FAIL - scope: changed'));
      expect(answer.toPerson, isEmpty);
      final kept = SessionStore(root).read(_session);
      final result = GateResult.parse(gate.outcome.resultText);
      expect(
        BlockedState.of(kept)?.digest,
        BlockedState.blocking(result)?.digest,
      );
    });

    test('asks the gate to judge the change since the mark of the session, '
        'with the full report among the reports of the session', () async {
      final root = await _projectWithSession();
      final gate = FakeGate.finding(_passesWithNews);

      await _turnEnd(root, gate).answer(_session);

      final [request] = gate.requests;
      final mark = SessionObservation.of(
        SessionStore(root).read(_session),
      )?.mark;
      expect(request.projectRoot, root);
      expect(request.mark, mark?.path);
      expect(
        request.reportPath,
        SessionReports.pathOf(scope: 'changed', session: _session),
      );
      expect(request.changes, isNull);
    });

    test('releases the agent with the notice that the gate still fails, in '
        'the state it was last blocked in', () async {
      final root = await _projectWithSession();
      final turnEnd = _turnEnd(root, FakeGate.finding(_fails, exitCode: 1));
      await _answered(turnEnd);

      final again = await _answered(turnEnd);

      expect(again.kind, TurnEndKind.stillFailing);
      expect(again.toAgent, isNull);
      expect(again.toPerson.first, startsWith('assay gate: STILL FAILING - '));
      expect(
        again.toPerson.first,
        endsWith('Full report: .dart_tool/assay/reports/gate-changed-s-s1.txt'),
      );
    });

    test('blocks again in another state, and after a pass', () async {
      final root = await _projectWithSession();
      final gate = FakeGate.finding(_fails, exitCode: 1);
      final turnEnd = _turnEnd(root, gate);
      await _answered(turnEnd);

      gate.outcome = FakeGate.finished(_failsOtherwise, exitCode: 1);
      expect((await _answered(turnEnd)).kind, TurnEndKind.block);

      gate.outcome = FakeGate.finished(_passesWithNews);
      await _answered(turnEnd);
      expect(BlockedState.of(SessionStore(root).read(_session)), isNull);

      gate.outcome = FakeGate.finished(_failsOtherwise, exitCode: 1);
      expect((await _answered(turnEnd)).kind, TurnEndKind.block);
    });

    test('blocks again where the block was never recorded', () async {
      final root = await _projectWithSession();
      final turnEnd = _turnEnd(root, FakeGate.finding(_fails, exitCode: 1));
      await turnEnd.answer(_session);

      expect((await turnEnd.answer(_session)).kind, TurnEndKind.block);
    });

    test('hands over what is new once, and passes in silence after', () async {
      final root = await _projectWithSession();
      final turnEnd = _turnEnd(root, FakeGate.finding(_passesWithNews));

      final first = await _answered(turnEnd);
      final second = await _answered(turnEnd);

      expect(first.kind, TurnEndKind.passWithNews);
      expect(first.toAgent, startsWith('assay gate: PASS - scope: changed'));
      expect(second.kind, TurnEndKind.silentPass);
      expect(second.toAgent, isNull);
      expect(
        SessionStore(root).read(_session)[DeliveredRecord.entry],
        isNotEmpty,
      );
    });

    test('records as delivered no result of a cross-file check that stood '
        'in the mark', () async {
      final root = await _projectWithSession();
      final gate = FakeGate.finding('messages/cross_file_part.result.json');
      final result = GateResult.parse(gate.outcome.resultText);
      final inMark = result.violations.where((it) => it.inMark ?? false);

      final answer = await _answered(_turnEnd(root, gate));

      final delivered = DeliveredRecord.of(SessionStore(root).read(_session));
      expect(answer.kind, TurnEndKind.passWithNews);
      expect(inMark, isNotEmpty);
      for (final violation in inMark) {
        expect(delivered.contains(violation.fingerprint), isFalse);
        expect(answer.toAgent, isNot(contains(violation.file)));
      }
    });

    test('tells the person once of a session it sees first', () async {
      final root = temporaryDirectory();
      final turnEnd = _turnEnd(root, FakeGate.finding(_passesWithNews));

      final first = await _answered(turnEnd);
      final second = await _answered(turnEnd);

      expect(first.toPerson, [
        startsWith(
          'assay gate: this session was first seen at 2026-11-24 09:00:00 '
          'UTC, by the turn-end hook,',
        ),
      ]);
      expect(second.toPerson, isEmpty);
    });

    test('tells the person, of a session it sees first, how often the hook '
        'after an edit failed in that session before, which left the '
        'session unseen, and of no failure of another session or of one '
        'whose session is not known', () async {
      final root = temporaryDirectory();
      final earlier = _started.subtract(const Duration(minutes: 1));
      HookLog(root, now: () => earlier)
        ..add(HookLog.afterEdit, 'no mark', session: _session)
        ..add(HookLog.afterEdit, 'no mark, again', session: _session)
        ..add(HookLog.afterEdit, 'no mark', session: 'session-2')
        ..add(HookLog.afterEdit, 'The hook input is not JSON');
      final turnEnd = _turnEnd(root, FakeGate.finding(_passesWithNews));

      final first = await _answered(turnEnd);
      final second = await _answered(turnEnd);

      expect(first.toPerson, [
        allOf(
          startsWith(
            'assay gate: this session was first seen at 2026-11-24 09:00:00 '
            'UTC, by the turn-end hook, so commits made earlier in this '
            'session were not judged.\n'
            'Before that, the hook after an edit failed 2 times in this '
            'session; `.dart_tool/assay_agent/hooks.log` says why.\n'
            'To avoid this, ',
          ),
        ),
      ]);
      expect(second.toPerson, isEmpty);
    });

    test('hands the list of changes from the session ledger where the mark '
        'was taken in no repository', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a() => 2;\n');
      final means = ObservationMeans(
        marker: _NoRepositoryMarker(),
        now: () => _started,
      );
      await recordFileTouch(
        projectRoot: root,
        touch: const FileTouch(
          session: _session,
          file: 'lib/a.dart',
          change: TextReplaced(before: '1', after: '2'),
        ),
        means: means,
      );
      final gate = FakeGate.finding(_passesWithNews);

      await _turnEnd(
        root,
        gate,
        marker: _NoRepositoryMarker(),
      ).answer(_session);

      expect(gate.requests.single.changes, {
        'changed': [
          {
            'path': 'lib/a.dart',
            'before': {'text': 'int a() => 1;\n'},
          },
        ],
      });
    });
  });

  group('the turn end of a session whose mark was taken in no repository', () {
    test('still hands the list of changes from the session ledger once the '
        'project is in a repository, as git has no commit that stands for '
        'the mark', () async {
      final root = temporaryDirectory();
      final means = ObservationMeans(
        marker: _NoRepositoryMarker(),
        now: () => _started,
      );
      writeFile(root, 'lib/a.dart', 'int a() => 1;\n');
      await recordFileTouch(
        projectRoot: root,
        touch: const FileTouch(
          session: _session,
          file: 'lib/a.dart',
          change: FileWritten(existedBefore: false),
        ),
        means: means,
      );
      final init = Process.runSync('git', ['init', '-q', root]);
      expect(init.exitCode, 0, reason: '${init.stderr}');
      final gate = FakeGate.finding(_passesWithNews);

      await _turnEnd(
        root,
        gate,
        marker: _NoRepositoryMarker(),
      ).answer(_session);

      expect(gate.requests.single.changes, {
        'changed': [
          {
            'path': 'lib/a.dart',
            'before': {'absent': true},
          },
        ],
      });
    });
  });

  group('the turn end where the change of the session holds a new '
      'suppression', () {
    test('blocks where the gate passes, for a suppression with a '
        'justification', () async {
      final root = await _projectWithSession();
      final gate = FakeGate.finding(_passesWithSuppression);

      final answer = await _answered(_turnEnd(root, gate));

      expect(answer.kind, TurnEndKind.block);
      expect(
        answer.toAgent,
        allOf(
          startsWith(
            'assay gate: PASS - blocked: new suppressions (1) - scope: '
            'changed files - ',
          ),
          contains(
            '\nNext: fix what each new suppression hides and delete the '
            'suppression. ',
          ),
          contains(
            'lib/changing.dart\n'
            '  2 ignore: assay/avoid_non_null_assertion - justified\n',
          ),
        ),
      );
      expect(answer.toPerson, isEmpty);
      expect(
        BlockedState.of(SessionStore(root).read(_session))?.digest,
        BlockedState.blocking(
          GateResult.parse(_resultOf(_passesWithSuppression)),
        )?.digest,
      );
    });

    test(
      'blocks where the gate passes, for one without a justification',
      () async {
        final root = await _projectWithSession();
        final gate = FakeGate(
          GateFinished(
            exitCode: 0,
            result: _unjustified(_passesWithSuppression),
          ),
        );

        final answer = await _answered(_turnEnd(root, gate));

        expect(answer.kind, TurnEndKind.block);
        expect(
          answer.toAgent,
          contains(
            '  2 ignore: assay/avoid_non_null_assertion - no '
            'justification\n',
          ),
        );
      },
    );

    test(
      'blocks where the gate fails, with the part of the suppressions',
      () async {
        final root = await _projectWithSession();
        final gate = FakeGate.finding(_failsWithSuppressions, exitCode: 1);

        final answer = await _answered(_turnEnd(root, gate));

        expect(answer.kind, TurnEndKind.block);
        expect(
          answer.toAgent,
          allOf(
            startsWith('assay gate: FAIL - blocked: new suppressions (3) - '),
            contains('\n\nNew suppressions (3) - they block the turn end, '),
          ),
        );
      },
    );

    test('releases the agent with the notice that the gate still fails, in '
        'the state it was last blocked in, and the person is told', () async {
      final root = await _projectWithSession();
      final turnEnd = _turnEnd(root, FakeGate.finding(_passesWithSuppression));
      await _answered(turnEnd);

      final again = await _answered(turnEnd);

      expect(again.kind, TurnEndKind.stillFailing);
      expect(again.toAgent, isNull);
      expect(again.toPerson, [
        startsWith(
          'assay gate: STILL FAILING - 0 blocking, 1 advisory, 1 new '
          'suppression, 1 configuration change, 2 changed files\n',
        ),
      ]);
    });

    test('passes once the suppression is deleted, as the gate does without '
        'it', () async {
      final root = await _projectWithSession();
      final gate = FakeGate.finding(_passesWithSuppression);
      final turnEnd = _turnEnd(root, gate);
      await _answered(turnEnd);

      gate.outcome = FakeGate.finished(_passesWithNews);
      final deleted = await _answered(turnEnd);
      final again = await _answered(turnEnd);

      expect(deleted.kind, TurnEndKind.passWithNews);
      expect(deleted.toAgent, startsWith('assay gate: PASS - scope: changed'));
      expect(BlockedState.of(SessionStore(root).read(_session)), isNull);
      expect(again.kind, TurnEndKind.silentPass);
    });
  });

  group('the turn end where the change of the session holds a new '
      'coverage-ignore comment', () {
    test('blocks where the gate passes, with the comments and what to do '
        'about them', () async {
      final root = await _projectWithSession();
      final gate = FakeGate.finding(_passesWithCoverageIgnores);

      final answer = await _answered(_turnEnd(root, gate));

      expect(answer.kind, TurnEndKind.block);
      expect(
        answer.toAgent,
        allOf(
          startsWith(
            'assay gate: PASS - blocked: new coverage-ignore comments (3) - '
            'scope: changed files - 0 blocking, 0 advisory, 3 new '
            'coverage-ignore comments, 1 changed file\n',
          ),
          contains(
            '\nNext: cover what each new coverage-ignore comment hides and '
            'delete the comment. ',
          ),
          contains(
            'lib/logging.dart\n'
            '  1 coverage:ignore-line\n'
            '  3 coverage:ignore-start\n'
            '  5 coverage:ignore-end\n',
          ),
        ),
      );
      expect(answer.toPerson, isEmpty);
      expect(
        BlockedState.of(SessionStore(root).read(_session))?.digest,
        BlockedState.blocking(
          GateResult.parse(_resultOf(_passesWithCoverageIgnores)),
        )?.digest,
      );
    });

    test('releases the agent with the notice that the gate still fails, in '
        'the state it was last blocked in, and the person is told', () async {
      final root = await _projectWithSession();
      final turnEnd = _turnEnd(
        root,
        FakeGate.finding(_passesWithCoverageIgnores),
      );
      await _answered(turnEnd);

      final again = await _answered(turnEnd);

      expect(again.kind, TurnEndKind.stillFailing);
      expect(again.toAgent, isNull);
      expect(again.toPerson, [
        startsWith(
          'assay gate: STILL FAILING - 0 blocking, 0 advisory, 3 new '
          'coverage-ignore comments, 1 changed file\n',
        ),
      ]);
    });

    test('lets the agent stop once the comments are deleted, as the gate '
        'passes without them', () async {
      final root = await _projectWithSession();
      final gate = FakeGate.finding(_passesWithCoverageIgnores);
      final turnEnd = _turnEnd(root, gate);
      await _answered(turnEnd);

      gate.outcome = GateFinished(
        exitCode: 0,
        result: _withoutCoverageIgnores(_passesWithCoverageIgnores),
      );
      final deleted = await _answered(turnEnd);

      expect(deleted.kind, TurnEndKind.silentPass);
      expect(deleted.toAgent, isNull);
      expect(BlockedState.of(SessionStore(root).read(_session)), isNull);
    });
  });

  group('the turn end where the gate could not run', () {
    Future<void> expectCouldNotRun(GateOutcome outcome, Matcher reason) async {
      final root = await _projectWithSession();
      final before = SessionStore(root).read(_session);

      final answer = await _answered(_turnEnd(root, FakeGate(outcome)));

      expect(answer.kind, TurnEndKind.couldNotRun);
      expect(answer.toAgent, isNull);
      expect(answer.toPerson, [
        allOf(startsWith('assay gate: COULD NOT RUN - '), reason),
      ]);
      expect(
        jsonEncode(SessionStore(root).read(_session)[DeliveredRecord.entry]),
        jsonEncode(before[DeliveredRecord.entry]),
      );
      expect(BlockedState.of(SessionStore(root).read(_session)), isNull);
    }

    test('releases the agent and says why, on exit code 3', () async {
      await expectCouldNotRun(
        const GateFinished(
          exitCode: 3,
          result: null,
          errors: 'the standard analysis command did not end',
        ),
        contains('the standard analysis command did not end'),
      );
    });

    test('releases the agent where assay wrote no result', () async {
      await expectCouldNotRun(
        const GateFinished(exitCode: 2, result: null),
        contains('exit code 2 and wrote no result'),
      );
    });

    test('releases the agent where the result cannot be read', () async {
      await expectCouldNotRun(
        const GateFinished(exitCode: 0, result: '{"schema": "assay.result/2"}'),
        contains('cannot be read'),
      );
    });

    test('tells the person once in a session that assay is missing', () async {
      final root = await _projectWithSession();
      final turnEnd = _turnEnd(
        root,
        FakeGate(const AssayNotStarted('`assay` could not be started')),
      );

      final first = await _answered(turnEnd);
      final second = await _answered(turnEnd);

      expect(first.kind, TurnEndKind.couldNotRun);
      expect(first.toPerson, [contains('`assay` could not be started')]);
      expect(second.kind, TurnEndKind.couldNotRun);
      expect(second.toPerson, isEmpty);
    });

    test('tells the person where the setting of the agent is set, where '
        'assay could not be started at the turn end or for the mark of a '
        'session it sees first', () async {
      const setting = AssaySetting(
        variable: 'OTHER_AGENT_ASSAY_COMMAND',
        named: 'the variable `OTHER_AGENT_ASSAY_COMMAND`',
        place: 'the variable `OTHER_AGENT_ASSAY_COMMAND`',
      );
      final notStarted = await _answered(
        _turnEnd(
          await _projectWithSession(),
          FakeGate(const AssayNotStarted('`assay` could not be started')),
          setting: setting,
        ),
      );
      final notMarked = await _answered(
        _turnEnd(
          temporaryDirectory(),
          FakeGate.finding(_passesWithNews),
          marker: FakeMarker(
            failure: const MarkFailure('`assay` gone', assayMissing: true),
          ),
          setting: setting,
        ),
      );

      for (final answer in [notStarted, notMarked]) {
        expect(answer.toPerson, [
          contains(
            'set the command that runs it in the variable '
            '`OTHER_AGENT_ASSAY_COMMAND`.',
          ),
        ]);
      }
    });

    test('tells the person that assay is missing where no mark could be '
        'taken for a session it sees first', () async {
      final root = temporaryDirectory();
      final turnEnd = _turnEnd(
        root,
        FakeGate.finding(_passesWithNews),
        marker: FakeMarker(
          failure: const MarkFailure('`assay` gone', assayMissing: true),
        ),
      );

      final first = await _answered(turnEnd);
      final second = await _answered(turnEnd);

      expect(first.toPerson, [contains('`assay` gone')]);
      expect(second.toPerson, isEmpty);
    });

    test('answers that it ended where the plugin was asked to end', () async {
      final root = await _projectWithSession();

      final answer = await _answered(
        _turnEnd(root, FakeGate(const GateEnded(.sigterm))),
      );

      expect(answer.kind, TurnEndKind.ended);
      expect(answer.endedBy, ProcessSignal.sigterm);
    });

    test('answers that it ended where the plugin was asked to end while '
        'the mark of a session it sees first was taken', () async {
      final root = temporaryDirectory();

      final answer = await _answered(
        _turnEnd(
          root,
          FakeGate.finding(_passesWithNews),
          marker: FakeMarker(
            failure: const MarkFailure(
              '`assay mark` was ended',
              endedBy: .sigint,
            ),
          ),
        ),
      );

      expect(answer.kind, TurnEndKind.ended);
      expect(answer.endedBy, ProcessSignal.sigint);
    });
  });
}

extension on GateOutcome {
  String get resultText => (this as GateFinished).result ?? '';
}
