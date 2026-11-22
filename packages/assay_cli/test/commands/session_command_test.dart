/// The command `session start --agent claude-code`, the hook at session
/// start of that agent: what it records, that it says nothing, and what
/// the gate at turn end then judges.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baseline_project.dart' show ProgramOutcome;
import '../support/gate_runs.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

final _now = DateTime.utc(2026, 11, 22, 9);

final _later = DateTime.utc(2026, 11, 22, 9, 30);

const _session = 'abc123';

const _asHook = ['--agent', 'claude-code'];

/// The input Claude Code gives a hook of its event `SessionStart`, for the
/// session [session] that started as [source] says.
String _hookInput({String source = 'startup', String session = _session}) =>
    jsonEncode({
      'session_id': session,
      'transcript_path': '/Users/someone/.claude/projects/p/$session.jsonl',
      'cwd': '/work/project',
      'permission_mode': 'default',
      'hook_event_name': 'SessionStart',
      'source': source,
      'model': 'a-model',
    });

/// Runs `session start` with [arguments] in the project at [root], as the
/// hook at session start does, with [input] on standard input: the input
/// of the session [_session] that is new unless given.
Future<ProgramOutcome> _start(
  String root, {
  String? input,
  List<String> arguments = _asHook,
  DateTime? at,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    ['session', 'start', ...arguments],
    workingDirectory: root,
    out: out,
    err: err,
    now: () => at ?? _now,
    git: hermeticGit,
    readInput: () async => input ?? _hookInput(),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}

/// What the per-session store of the project at [root] holds of the moment
/// the session [session] was first observed.
SessionObservation? _observationOf(String root, [String session = _session]) =>
    SessionObservation.of(SessionStore(root).read(session));

/// The lines of the log of the hooks in the project at [root]; none when
/// there is no log.
List<String> _logOf(String root) {
  final log = File(p.join(root, '.dart_tool', 'assay', 'ledger.log'));
  return log.existsSync() ? log.readAsLinesSync() : const [];
}

/// Every file below [root] outside the repository's own directory, by its
/// path relative to it, with forward slashes.
List<String> _filesBelow(String root) => [
  for (final entity in Directory(root).listSync(recursive: true))
    if (entity is File)
      p.posix.joinAll(p.split(p.relative(entity.path, from: root))),
].where((file) => !file.startsWith('.git/')).toList()..sort();

/// Expects that [run] was silent and ended with the exit code 0.
void _expectSilent(ProgramOutcome run) {
  expect(run.exitCode, 0);
  expect(run.out, isEmpty);
  expect(run.err, isEmpty);
}

/// A project in a throwaway repository, all of it committed, with no
/// violation in it. The repository ignores `.dart_tool/`, as a project
/// does.
Future<ThrowawayRepository> _repository() async {
  final root = await temporaryProject({
    '.gitignore': '.dart_tool/\n',
    'analysis_options.yaml': adoptsCore,
    'lib/clean.dart': 'int one() => 1;\n',
  });
  return ThrowawayRepository.at(root)..commit();
}

void main() {
  group('session start --agent claude-code', () {
    test('observes the session the hook input names, as the hook at '
        'session start: the time, and in a repository the session base, '
        'the commit that is checked out; it prints nothing and exits with '
        '0', () async {
      final repository = await _repository();
      final checkedOut = repository.currentCommit;

      final run = await _start(repository.root);

      _expectSilent(run);
      expect(
        _observationOf(repository.root),
        SessionObservation(
          firstObserved: _now,
          firstObservedBy: SessionObserver.sessionStart,
          base: SessionBase.commit(checkedOut),
        ),
      );
      expect(_observationOf(repository.root)?.fromItsStart, isTrue);
      expect(
        BaselineMark.of(SessionStore(repository.root).read(_session))?.before,
        const NoBeforeState(),
      );
      expect(_logOf(repository.root), isEmpty);
    });

    test('writes into the per-session store and nowhere else, and starts '
        'no analysis', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');

      _expectSilent(await _start(root));

      expect(_filesBelow(root), [
        '${SessionStore.directory}/s-$_session.json',
        '${SessionStore.directory}/s-$_session.json.lock',
        'lib/a.dart',
      ]);
      expect(_observationOf(root)?.base, isNull);
    });

    test('takes the configuration mark of the session: the options files '
        'as they are before the session does anything, so that the gate '
        'lists what the session changes in them, in a project in no '
        'repository', () async {
      const switchedOff =
          '${adoptsCore}assay:\n  rules:\n    avoid_dynamic: false\n';
      final root = await temporaryProject({
        'analysis_options.yaml': adoptsCore,
        'lib/clean.dart': 'int one() => 1;\n',
      });

      _expectSilent(await _start(root));
      writeFile(root, 'analysis_options.yaml', switchedOff);
      _expectSilent(await _start(root, at: _later));
      final judged = await runGate(root, [
        '--scope',
        'changed',
        '--reporter',
        'json',
      ]);

      expect(
        ConfigurationMark.of(
          SessionStore(root).read(_session),
        )?.before(p.toUri(p.join(root, 'analysis_options.yaml'))),
        const BeforeText(adoptsCore),
      );
      expect(judged.exitCode, 0);
      expect(judged.result?['configurationChanges'], [
        {
          'key': 'assay.rules.avoid_dynamic.enabled',
          'before': true,
          'after': false,
        },
      ]);
      expect(_logOf(root), isEmpty);
    });

    test('does not fail on an options file that cannot be read: the '
        'session is observed all the same', () async {
      final root = await temporaryProject({
        'analysis_options.yaml': adoptsCore,
      });
      final options = p.join(root, 'analysis_options.yaml');
      Process.runSync('chmod', ['000', options]);
      addTearDown(() => Process.runSync('chmod', ['644', options]));

      final run = await _start(root);

      _expectSilent(run);
      expect(_observationOf(root)?.firstObserved, _now);
      expect(
        ConfigurationMark.of(
          SessionStore(root).read(_session),
        )?.before(p.toUri(options)),
        const NoBeforeState(),
      );
      expect(_logOf(root), isEmpty);
    }, testOn: '!windows');

    test('does nothing for a session that is in the store: a session that '
        'is resumed, or starts again after its conversation was compacted, '
        'keeps its session base, whatever was committed since', () async {
      final repository = await _repository();
      final checkedOut = repository.currentCommit;
      await _start(repository.root);
      repository
        ..write('lib/more.dart', 'int two() => 2;\n')
        ..commit('A commit of the agent');

      for (final source in ['resume', 'compact', 'startup', 'clear']) {
        _expectSilent(
          await _start(
            repository.root,
            input: _hookInput(source: source),
            at: _later,
          ),
        );
      }

      expect(
        _observationOf(repository.root),
        SessionObservation(
          firstObserved: _now,
          firstObservedBy: SessionObserver.sessionStart,
          base: SessionBase.commit(checkedOut),
        ),
      );
    });

    test('observes a session that goes on from earlier work and is not in '
        'the store as one that was not observed from its start: its '
        'session base is taken now, and what it committed before is not '
        'known', () async {
      final repository = await _repository();

      for (final source in ['resume', 'compact']) {
        _expectSilent(
          await _start(
            repository.root,
            input: _hookInput(source: source, session: source),
          ),
        );

        final observation = _observationOf(repository.root, source);
        expect(observation?.firstObservedBy, SessionObserver.sessionContinued);
        expect(observation?.fromItsStart, isFalse);
        expect(observation?.base, SessionBase.commit(repository.currentCommit));
      }
    });

    test('fixes the session base before the session does anything: a '
        'violation the agent commits in its first turn, without an edit '
        'that the hook after an edit would see, fails the gate at turn '
        'end', () async {
      final repository = await _repository();
      await _start(repository.root);
      // Written by a shell command, and committed: no hook after an edit
      // ran, and nothing differs from the commit that is checked out.
      repository
        ..write('lib/violating.dart', assertion)
        ..commit('A commit of the agent');

      final gate = await runGate(
        repository.root,
        _asHook,
        input: claudeCodeTurnEndInput(),
      );

      expect(gate.exitCode, 0);
      expect(gate.result?.keys, ['decision', 'reason']);
      expect(gate.result, containsPair('decision', 'block'));
      expect(
        gate.result?['reason'],
        allOf(
          startsWith(
            'assay gate: FAIL - scope: changed files - 1 blocking, 0 '
            'advisory, 1 changed file\n',
          ),
          contains('lib/violating.dart'),
          contains('avoid_non_null_assertion'),
        ),
      );
    });
  });

  group('where the per-session store is removed during a session, as '
      '`flutter clean` removes it,', () {
    test('the gate at turn end sees the session for the first time: it '
        'judges what differs from the commit that is checked out now, '
        'tells the person that what the session committed before was not '
        'judged, and does not hold the agent for it', () async {
      final repository = await _repository();
      await _start(repository.root);
      repository
        ..write('lib/violating.dart', assertion)
        ..commit('A commit of the agent');
      Directory(
        p.join(repository.root, '.dart_tool', 'assay'),
      ).deleteSync(recursive: true);

      final gate = await runGate(
        repository.root,
        _asHook,
        input: claudeCodeTurnEndInput(),
      );

      expect(gate.exitCode, 0);
      expect(gate.result, {
        'systemMessage':
            'assay gate: this session was first seen at 2026-11-22 10:00:00 '
            'UTC, by the turn-end hook, so commits made earlier in this '
            'session were not judged.\n'
            'To avoid this, wire the session-start hook (`assay session '
            'start`) and do not remove `.dart_tool/assay` during a session.',
      });
    });

    test('what the session has not committed is judged all the same, and '
        'the notice goes with the block', () async {
      final repository = await _repository();
      await _start(repository.root);
      repository
        ..write('lib/committed.dart', assertion)
        ..commit('A commit of the agent')
        ..write('lib/violating.dart', assertion);
      Directory(
        p.join(repository.root, '.dart_tool', 'assay'),
      ).deleteSync(recursive: true);

      final gate = await runGate(
        repository.root,
        _asHook,
        input: claudeCodeTurnEndInput(),
      );

      expect(gate.result?.keys, ['decision', 'reason', 'systemMessage']);
      expect(gate.result, containsPair('decision', 'block'));
      expect(
        gate.result?['reason'],
        allOf(
          contains('lib/violating.dart'),
          isNot(contains('lib/committed.dart')),
        ),
      );
      expect(gate.result?['systemMessage'], contains('first seen at '));
    });

    test('a session that is resumed afterwards is observed by the hook at '
        'session start as one that was continued, and the person is told '
        'at its next turn end', () async {
      final repository = await _repository();
      await _start(repository.root);
      Directory(
        p.join(repository.root, '.dart_tool', 'assay'),
      ).deleteSync(recursive: true);
      await _start(repository.root, input: _hookInput(source: 'resume'));

      final gate = await runGate(
        repository.root,
        _asHook,
        input: claudeCodeTurnEndInput(),
      );

      expect(gate.result, {
        'systemMessage':
            'assay gate: this session was first seen at 2026-11-22 09:00:00 '
            'UTC, by the session-start hook when the session was continued, '
            'so commits made earlier in this session were not judged.\n'
            'To avoid this, do not remove `.dart_tool/assay` during a '
            'session.',
      });
    });
  });

  group('session start --agent claude-code prints nothing, exits with 0 '
      'and observes nothing', () {
    test('on malformed hook input, which goes to the log of the hooks '
        'under `.dart_tool/assay/`', () async {
      final root = temporaryDirectory();

      final runs = [
        await _start(root, input: ''),
        await _start(root, input: '[]'),
        await _start(
          root,
          input: jsonEncode({
            'session_id': _session,
            'hook_event_name': 'Stop',
          }),
        ),
        await _start(
          root,
          input: jsonEncode({
            'session_id': _session,
            'hook_event_name': 'SessionStart',
          }),
        ),
      ];

      runs.forEach(_expectSilent);
      expect(_logOf(root), hasLength(4));
      expect(
        _logOf(root),
        everyElement(
          startsWith('2026-11-22T09:00:00.000Z session start: The hook input '),
        ),
      );
      expect(_filesBelow(root), ['.dart_tool/assay/ledger.log']);
    });

    test('when the state of the session cannot be read: it is left as it '
        'is, and the log says why', () async {
      final root = temporaryDirectory();
      const state = '${SessionStore.directory}/s-$_session.json';
      writeFile(root, state, 'not JSON');

      _expectSilent(await _start(root));

      expect(
        File(p.joinAll([root, ...p.posix.split(state)])).readAsStringSync(),
        'not JSON',
      );
      expect(
        _logOf(root).single,
        allOf(
          startsWith('2026-11-22T09:00:00.000Z session start: '),
          contains('cannot be read: it is not JSON'),
        ),
      );
    });
  });

  group('session start, used wrongly,', () {
    test('says how it is used and exits with 2, as every command, when no '
        'agent is named', () async {
      final root = temporaryDirectory();

      final noAgent = await _start(root, arguments: const []);

      expect(noAgent.exitCode, 2);
      expect(noAgent.out, isEmpty);
      expect(noAgent.err, startsWith('`session start` needs `--agent`'));
      expect(noAgent.err, contains('Usage: assay session start'));
      expect(_filesBelow(root), isEmpty);
    });

    test('never exits with 2 once an agent is named, and prints nothing '
        'on standard output, which Claude Code would hand to the agent as '
        'context: it could not run, says so in one line on standard error '
        'and exits with 3', () async {
      final root = temporaryDirectory();

      final runs = [
        await _start(root, arguments: const ['--agent', 'another']),
        await _start(root, arguments: const [..._asHook, 'now']),
        await _start(
          root,
          arguments: const ['--agent=claude-code', '--no-such-option'],
        ),
      ];

      for (final run in runs) {
        expect(run.exitCode, 3);
        expect(run.out, isEmpty);
        expect(run.err, startsWith('assay could not run: '));
        expect(run.err, isNot(contains('Usage: ')));
        expect(LineSplitter.split(run.err), hasLength(1));
      }
      expect(
        runs[1].err,
        'assay could not run: `session start` takes no argument, and was '
        'given `now`.\n',
      );
      expect(_filesBelow(root), isEmpty);
    });
  });
}
