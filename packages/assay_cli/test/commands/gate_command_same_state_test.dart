/// The command `gate --agent claude-code` at a turn end at which the gate
/// fails as it did when the agent was last blocked, with assay's own engine
/// for real and a standard analysis command that is recorded: the agent is
/// blocked once in a state, and released, with a notice for the person,
/// when it stops again without having changed anything.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _session = 'abc123';

const _report = '.dart_tool/assay/reports/gate-changed-s-abc123.txt';

const _oneBlocking = '1 blocking, 0 advisory, 1 changed file';

/// Another function with one violation of the blocking rule
/// `avoid_non_null_assertion`: the same rule violated differently.
const _anotherAssertion = 'int sizeOf(List<int>? all) => all!.length;\n';

/// A project in no repository, with a blocking violation of a rule of
/// assay in `lib/violating.dart` and in `lib/untouched.dart` and none in
/// `lib/clean.dart`, with [files] added or in place of those, in which the
/// hook at session start has observed the session [_session].
Future<String> _project([Map<String, String> files = const {}]) async {
  final root = await temporaryProject({
    ...publishablePackage,
    'analysis_options.yaml': adoptsCore,
    'lib/violating.dart': assertion,
    'lib/untouched.dart': assertion,
    'lib/clean.dart': 'int one() => 1;\n',
    ...files,
  });
  observe(root);
  return root;
}

/// Records in the session ledger of [session] that the agent wrote the
/// file of the project at [root] at [file], a path relative to the root
/// with forward slashes, as the hook after an edit does.
void _touch(String root, String file, {String session = _session}) {
  recordFileTouch(
    projectRoot: root,
    touch: FileTouch(
      session: session,
      file: p.joinAll([root, ...p.posix.split(file)]),
      change: const FileWritten(existedBefore: true),
    ),
    means: ObservationMeans(
      configurationMark: markOf(root),
      now: () => theDayOfTheGate,
      git: hermeticGit,
    ),
  );
}

/// Writes [content] to the file of the project at [root] at [file], and
/// records the touch, as an agent that edits the file does.
void _edit(String root, String file, String content) {
  writeFile(root, file, content);
  _touch(root, file);
}

/// Runs `gate --agent claude-code` in the project at [root], as the hook
/// at turn end does, for the session [session].
Future<GateRunOutcome> _hook(
  String root, {
  String session = _session,
  bool alreadyContinuing = false,
  RunSetup setup = const RunSetup(),
}) => runGate(
  root,
  ['--agent', 'claude-code'],
  input: claudeCodeTurnEndInput(
    session: session,
    alreadyContinuing: alreadyContinuing,
  ),
  setup: setup,
);

/// What [run] printed on standard output, as the one JSON object a hook of
/// Claude Code may print there: on one line, with nothing around it.
Map<String, Object?> _decisionOf(GateRunOutcome run) {
  expect(run.exitCode, 0);
  expect(run.out, allOf(startsWith('{'), endsWith('}\n')));
  expect(LineSplitter.split(run.out), hasLength(1));
  return jsonDecode(run.out) as Map<String, Object?>;
}

/// Expects that [run] blocks the stop of the agent and shows the person
/// nothing, and returns the reason it blocks with.
String _expectBlocked(GateRunOutcome run) {
  final decision = _decisionOf(run);
  expect(decision.keys, ['decision', 'reason']);
  expect(decision, containsPair('decision', 'block'));
  return jsonText(decision['reason']);
}

/// What the person is shown when the agent is released from a gate that
/// still fails with [counts], whose full report is at [report].
String _stillFailing(String counts, {String report = _report}) =>
    'assay gate: STILL FAILING - $counts\n'
    'The agent stopped without changing anything since it was last told '
    'what fails, and was not held again.\n'
    'Full report: $report';

/// Expects that [run] released the agent from a gate that still fails with
/// [counts]: the hook ends with 0, and standard output is exactly the one
/// JSON object that holds the notice for the person and no decision.
void _expectReleased(
  GateRunOutcome run, {
  String counts = _oneBlocking,
  String report = _report,
}) {
  expect(run.exitCode, 0);
  expect(run.err, isEmpty);
  expect(
    run.out,
    '${jsonEncode({'systemMessage': _stillFailing(counts, report: report)})}\n',
  );
}

/// The state the store of the project at [root] says the agent of
/// [session] was last blocked in.
BlockedState? _blockedState(String root, {String session = _session}) =>
    BlockedState.of(SessionStore(root).read(session));

/// A standard output that takes nothing: what the turn-end hook writes to
/// when it is ended, or its agent is gone, before its answer is out.
final class _BrokenOutput implements StringSink {
  @override
  void write(Object? object) =>
      throw const FileSystemException('Broken pipe', 'standard output');

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      write(objects.join(separator));

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  void writeln([Object? object = '']) => write('$object\n');
}

/// Runs the turn-end hook in the project at [root] with a standard output
/// that takes nothing, and returns its exit code: the answer of this run
/// never reaches the agent.
Future<int> _hookWhoseAnswerIsLost(String root) => runAssay(
  ['gate', '--agent', 'claude-code'],
  const RunSetup().environment(
    root,
    out: _BrokenOutput(),
    err: StringBuffer(),
    input: claudeCodeTurnEndInput(),
  ),
);

void main() {
  group('gate --agent claude-code blocks the agent once in a state, and '
      'releases it, with a notice for the person, when the gate fails '
      'again in the state the agent was last blocked in:', () {
    test('the first turn end blocks with the message of the gate, and the '
        'identical one after it lets the agent stop, hands it nothing, '
        'and shows the person that the gate still fails', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final first = await _hook(root);
      final second = await _hook(root);

      expect(
        _expectBlocked(first),
        startsWith('assay gate: FAIL - scope: changed files - $_oneBlocking\n'),
      );
      _expectReleased(second);
      final answer = jsonDecode(second.out) as Map<String, Object?>;
      expect(answer.keys, ['systemMessage']);
      expect(answer, isNot(contains('decision')));
      expect(answer['systemMessage'], isNot(contains('lib/violating.dart')));
    });

    test('it judges at the turn end that releases as at every other: the '
        'release is decided after the judgement, and the full report is '
        'written again', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      await _hook(root, setup: RunSetup(analysis: analysis));
      File(p.joinAll([root, ...p.posix.split(_report)])).deleteSync();
      final second = await _hook(root, setup: RunSetup(analysis: analysis));

      _expectReleased(second);
      expect(analysis.calls, hasLength(2));
      expect(
        fullReportOf(root, _report),
        allOf(contains('lib/violating.dart'), contains('Timings: ')),
      );
    });

    test('every identical turn end after it releases again, with the '
        'notice again: the gate is still failing', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      _expectBlocked(await _hook(root));
      for (var turnEnd = 0; turnEnd < 3; turnEnd++) {
        _expectReleased(await _hook(root));
      }
    });

    test('whether the hook input says that the agent is already '
        'continuing decides nothing: a first block is a block with it, '
        'and a later turn that changed nothing is released without '
        'it', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final first = await _hook(root, alreadyContinuing: true);
      final continuing = await _hook(root, alreadyContinuing: true);
      final laterTurn = await _hook(root);

      _expectBlocked(first);
      _expectReleased(continuing);
      _expectReleased(laterTurn);
    });

    test('the same holds for every way in which the gate fails: a '
        'configuration error blocks once, and is told to the person when '
        'nothing was changed', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  excluded:\n    - lib/legacy/**\n',
      });
      _touch(root, 'lib/violating.dart');

      final first = await _hook(root);
      final second = await _hook(root);
      writeFile(root, 'analysis_options.yaml', adoptsCore);
      final corrected = await _hook(root);

      expect(_expectBlocked(first), contains('assay.excluded'));
      _expectReleased(
        second,
        counts: '1 configuration error, nothing is judged reliably',
      );
      expect(
        _expectBlocked(corrected),
        startsWith('assay gate: FAIL - scope: changed files - $_oneBlocking'),
      );
    });

    test('and a changed file that does not compile blocks once', () async {
      final root = await _project({'lib/broken.dart': doesNotCompile});
      _touch(root, 'lib/broken.dart');

      final first = await _hook(root);
      final second = await _hook(root);

      expect(_expectBlocked(first), contains('Compile errors'));
      _expectReleased(
        second,
        counts: '0 blocking, 0 advisory, 1 file not judged, 1 changed file',
      );
    });
  });

  group('gate --agent claude-code blocks again as soon as anything of the '
      'state is another:', () {
    test('a changed file that is edited and still violates blocks again, '
        'although what fails reads the same, and the identical turn end '
        'after it releases', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final first = await _hook(root);
      _edit(root, 'lib/violating.dart', '$assertion// Still there.\n');
      final edited = await _hook(root);
      final unchanged = await _hook(root);

      expect(_expectBlocked(edited), _expectBlocked(first));
      _expectReleased(unchanged);
    });

    test('a violation that is fixed passes, and nothing is shown to the '
        'person', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      _expectBlocked(await _hook(root));
      _edit(root, 'lib/violating.dart', assertionFixed);
      final fixed = await _hook(root);

      expect(fixed.exitCode, 0);
      expect(fixed.out, isEmpty);
      expect(fixed.err, isEmpty);
      expect(_blockedState(root), isNull);
    });

    test('a gate that passed in between has forgotten the state: the same '
        'violation written again blocks again', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final first = await _hook(root);
      _edit(root, 'lib/violating.dart', assertionFixed);
      await _hook(root);
      _edit(root, 'lib/violating.dart', assertion);
      final again = await _hook(root);

      expect(_expectBlocked(again), _expectBlocked(first));
    });

    test('a second file that gains a violation blocks again', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      _expectBlocked(await _hook(root));
      _edit(root, 'lib/clean.dart', _anotherAssertion);
      final second = await _hook(root);

      expect(
        _expectBlocked(second),
        startsWith(
          'assay gate: FAIL - scope: changed files - 2 blocking, 0 '
          'advisory, 2 changed files\n',
        ),
      );
    });

    test('a file more in the change blocks again, also one in which '
        'nothing fails', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      _expectBlocked(await _hook(root));
      _touch(root, 'lib/clean.dart');
      final second = await _hook(root);

      expect(
        _expectBlocked(second),
        startsWith(
          'assay gate: FAIL - scope: changed files - 1 blocking, 0 '
          'advisory, 2 changed files\n',
        ),
      );
    });

    test('after a release, a file that is edited to violate differently '
        'blocks', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      _expectBlocked(await _hook(root));
      _expectReleased(await _hook(root));
      _edit(root, 'lib/violating.dart', _anotherAssertion);
      final edited = await _hook(root);

      expect(_expectBlocked(edited), contains('1:34 avoid_non_null_assertion'));
      _expectReleased(await _hook(root));
    });

    test('a state that goes back to an earlier one blocks: only the state '
        'of the last block is held', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      _expectBlocked(await _hook(root));
      _edit(root, 'lib/violating.dart', _anotherAssertion);
      _expectBlocked(await _hook(root));
      _edit(root, 'lib/violating.dart', assertion);

      _expectBlocked(await _hook(root));
    });

    test('a changed file that cannot be read gives no state to compare, '
        'so the gate blocks at every turn end', () async {
      final root = await _project({'notes.txt': 'A note.\n'});
      _touch(root, 'lib/violating.dart');
      _touch(root, 'notes.txt');
      final notes = p.join(root, 'notes.txt');
      Process.runSync('chmod', ['000', notes]);
      addTearDown(() => Process.runSync('chmod', ['644', notes]));

      _expectBlocked(await _hook(root));
      _expectBlocked(await _hook(root));
      expect(_blockedState(root), isNull);
    }, testOn: '!windows');
  });

  group('the state an agent was last blocked in is kept for its session, '
      'and only by the turn-end hook:', () {
    test('a run by hand releases nobody and records nothing: it fails as '
        'often as it is run, and the state of the last block stays as the '
        'hook left it', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      const byHand = ['--scope', 'changed', '--session', _session];

      final before = await runGate(root, byHand);
      final neverBlocked = _blockedState(root);
      _expectBlocked(await _hook(root));
      final blockedIn = _blockedState(root);
      final first = await runGate(root, byHand);
      final second = await runGate(root, byHand);

      expect(before.exitCode, 1);
      expect(neverBlocked, isNull);
      expect(blockedIn, isNotNull);
      for (final run in [before, first, second]) {
        expect(run.exitCode, 1);
        expect(run.out, contains('lib/violating.dart'));
        expect('${run.out}${run.err}', isNot(contains('STILL FAILING')));
      }
      expect(_blockedState(root), blockedIn);
    });

    test('a run by hand before the first turn end does not stand for a '
        'block: the hook still blocks', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      await runGate(root, ['--scope', 'changed', '--session', _session]);
      await runGate(root, ['--scope', 'changed', '--session', _session]);

      _expectBlocked(await _hook(root));
    });

    test('two sessions do not see the state of each other: each is '
        'blocked once in the same change, and each is released by its '
        'own block alone', () async {
      const other = 'another';
      const otherReport = '.dart_tool/assay/reports/gate-changed-s-another.txt';
      final root = await _project();
      observe(root, session: other);
      _touch(root, 'lib/violating.dart');
      _touch(root, 'lib/violating.dart', session: other);

      final first = await _hook(root);
      final ofTheOther = await _hook(root, session: other);
      final second = await _hook(root);
      final ofTheOtherAgain = await _hook(root, session: other);

      _expectBlocked(first);
      _expectBlocked(ofTheOther);
      _expectReleased(second);
      _expectReleased(ofTheOtherAgain, report: otherReport);
    });
  });

  group('gate --agent claude-code, where the agent is released from a gate '
      'that still fails,', () {
    test('shows the person what else it has to tell below that '
        'notice', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      _expectBlocked(await _hook(root));
      HookLog(
        root,
        now: () => theDayOfTheGate,
      ).add(HookLog.afterEdit, 'The hook input is not JSON.');
      final second = await _hook(root);

      expect(_decisionOf(second), {
        'systemMessage':
            '${_stillFailing(_oneBlocking)}\n'
            'assay gate: the hook after an edit failed 1 time since this '
            'session was first seen; see `.dart_tool/assay/ledger.log`.',
      });
    });

    test('keeps the record of what was delivered as a block does: what '
        'the failing gate showed is not handed over again once the gate '
        'passes', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      _touch(root, 'lib/clean.dart');
      RecordedRuns advisory() => RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'prefer_single_quotes',
            file: p.join(root, 'lib', 'clean.dart'),
          ),
        ]),
        exitCode: 1,
      );

      _expectBlocked(await _hook(root, setup: RunSetup(analysis: advisory())));
      _expectReleased(
        await _hook(root, setup: RunSetup(analysis: advisory())),
        counts: '1 blocking, 1 advisory, 2 changed files',
      );
      _edit(root, 'lib/violating.dart', assertionFixed);
      final passing = await _hook(root, setup: RunSetup(analysis: advisory()));

      expect(passing.out, isEmpty);
    });
  });

  group('gate --agent claude-code, in a project in a repository, takes the '
      'state from the change that git names:', () {
    /// A project in a throwaway repository that does not ignore
    /// `.dart_tool/`, all of it committed, in which the session
    /// [_session] was observed at that commit.
    Future<ThrowawayRepository> observedRepository() async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
        'lib/changing.dart': assertionFixed,
        'lib/clean.dart': 'int one() => 1;\n',
      });
      final repository = ThrowawayRepository.at(root)..commit();
      observe(root);
      return repository;
    }

    test('what assay itself writes under `.dart_tool/` at each turn end '
        'is no part of the state, also where git names those files as '
        'changed: the identical turn end releases', () async {
      final repository = await observedRepository();
      repository.write('lib/changing.dart', assertion);

      _expectBlocked(await _hook(repository.root));
      _expectReleased(await _hook(repository.root));
      _expectReleased(await _hook(repository.root));
    });

    test('a file in any other directory that holds no source of the '
        'project is part of the state like every changed file: one that '
        'is written there blocks again', () async {
      final repository = await observedRepository();
      repository.write('lib/changing.dart', assertion);

      _expectBlocked(await _hook(repository.root));
      repository.write('.config/notes.txt', 'A note.\n');
      final withIt = await _hook(repository.root);
      repository.write('.config/notes.txt', 'Another note.\n');
      final withItEdited = await _hook(repository.root);

      _expectBlocked(withIt);
      _expectBlocked(withItEdited);
      _expectReleased(await _hook(repository.root));
    });

    test('a new file blocks again, also one that is no Dart file, and so '
        'does a file that is gone again, and one that is deleted', () async {
      final repository = await observedRepository();
      repository.write('lib/changing.dart', assertion);
      Future<GateRunOutcome> turnEnd() => _hook(repository.root);

      _expectBlocked(await turnEnd());
      repository.write('notes.txt', 'A note.\n');
      final withNewFile = await turnEnd();
      final unchanged = await turnEnd();
      repository.delete('notes.txt');
      final withoutIt = await turnEnd();
      repository.delete('lib/clean.dart');
      final withDeletedFile = await turnEnd();

      _expectBlocked(withNewFile);
      _expectReleased(unchanged);
      _expectBlocked(withoutIt);
      _expectBlocked(withDeletedFile);
      _expectReleased(await turnEnd());
    });

    test('a commit of the change is no change of it: the change is what '
        'differs from the session base, before the commit and after', () async {
      final repository = await observedRepository();
      repository.write('lib/changing.dart', assertion);

      _expectBlocked(await _hook(repository.root));
      repository
        ..git(['add', 'lib/changing.dart'])
        ..git(['commit', '--quiet', '--message', 'Keep it']);

      _expectReleased(await _hook(repository.root));
    });

    test('where the configuration is in error and git does not say what '
        'the change is, there is no state to compare, so the gate blocks '
        'at every turn end', () async {
      final repository = await observedRepository();
      repository.write('analysis_options.yaml', 'include: no_such.yaml\n');
      const noGit = GitProgram(executable: 'no-such-git-program');

      final first = await _hook(
        repository.root,
        setup: const RunSetup(git: noGit),
      );
      final second = await _hook(
        repository.root,
        setup: const RunSetup(git: noGit),
      );

      expect(_expectBlocked(first), contains('configuration error'));
      expect(_expectBlocked(second), _expectBlocked(first));
      expect(_blockedState(repository.root), isNull);
    });
  });

  group('gate --agent claude-code, when its answer does not get out,', () {
    test('keeps no state the agent was blocked in: the agent was never '
        'told what fails, so the next turn end blocks it, and does not '
        'release it', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final lost = await _hookWhoseAnswerIsLost(root);
      final state = SessionStore(root).read(_session);
      final next = await _hook(root);
      final afterIt = await _hook(root);

      expect(lost, 3);
      expect(BlockedState.of(state), isNull);
      expect(_expectBlocked(next), contains('assay gate: FAIL'));
      expect(_decisionOf(afterIt).keys, ['systemMessage']);
    });

    test('keeps no record of what it would have delivered: what is new '
        'and fails nothing is handed over at the next turn end', () async {
      final root = await _project({
        'lib/suppressed.dart':
            '// The value is checked by the caller.\n'
            '// ignore: assay/avoid_non_null_assertion\n'
            'int lengthOf(String? text) => text!.length;\n',
      });
      _edit(
        root,
        'lib/clean.dart',
        '// Checked by the caller.\n'
            '// ignore: assay/avoid_non_null_assertion\n'
            'int one(int? value) => value!;\n',
      );

      final lost = await _hookWhoseAnswerIsLost(root);
      final delivered = DeliveredRecord.of(SessionStore(root).read(_session));
      final next = await _hook(root);
      final afterIt = await _hook(root);

      expect(lost, 3);
      expect(delivered.keys, isEmpty);
      expect(_decisionOf(next).keys, ['hookSpecificOutput']);
      expect(afterIt.out, isEmpty);
    });
  });
}
