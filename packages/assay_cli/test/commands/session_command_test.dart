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
    CommandEnvironment(
      workingDirectory: root,
      out: out,
      err: err,
      now: () => at ?? _now,
      git: hermeticGit,
      readInput: () async => input ?? _hookInput(),
    ),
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
    ...publishablePackage,
    '.gitignore': '.dart_tool/\n',
    'analysis_options.yaml': adoptsCore,
    'lib/clean.dart': 'int one() => 1;\n',
  });
  return ThrowawayRepository.at(root)..commit();
}

void main() {
  group('session start --agent claude-code', () {
    test('keeps, in a repository, the Dart files that git ignores at that '
        'moment and that are source of the project: none in a directory '
        'of a tool, and none that the configuration excludes', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        '.gitignore': '.dart_tool/\nbuild/\n*.g.dart\n*.freezed.dart\n',
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  exclude:\n    - "**/*.freezed.dart"\n',
        'lib/clean.dart': 'int one() => 1;\n',
        'lib/model.g.dart': 'int generated = 1;\n',
        'lib/model.freezed.dart': 'int generated = 2;\n',
        'build/output.dart': 'int built = 1;\n',
        '.dart_tool/build/entrypoint.dart': 'void main() {}\n',
      });
      ThrowawayRepository.at(root).commit();

      _expectSilent(await _start(root));

      expect(_observationOf(root)?.ignored?.files, {
        'build/output.dart',
        'lib/model.g.dart',
      });
      expect(SessionStore(root).read(_session)['ignoredFiles'], [
        'build/output.dart',
        'lib/model.g.dart',
      ]);
    });

    test('keeps no ignored files for a project in no repository', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
        'lib/clean.dart': 'int one() => 1;\n',
      });

      _expectSilent(await _start(root));

      expect(_observationOf(root)?.firstObserved, _now);
      expect(_observationOf(root)?.ignored, isNull);
    });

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
          ignored: IgnoredFiles(const []),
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
        ...publishablePackage,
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
        'session is observed all the same, and its configuration mark says '
        'that the file could not be read', () async {
      final root = await temporaryProject({
        ...publishablePackage,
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
        const UnreadableBeforeState(),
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
          ignored: IgnoredFiles(const []),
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

  group('session start --agent claude-code keeps house', () {
    final old = _now.subtract(const Duration(days: 30));
    final young = _now.subtract(const Duration(days: 1));

    /// Writes for [session] in the project at [root], and a full report of
    /// the gate at turn end, as if both had last been written at
    /// [written]. Returns the paths of the files, relative to [root].
    List<String> kept(String root, String session, DateTime written) {
      SessionStore(root).update(session, (state) => state.withEntry('of', 1));
      final state = '${SessionStore.directory}/s-$session.json';
      final report = GateReports.pathOf(
        scope: ResultScope.changed,
        session: session,
      );
      writeFile(root, report, 'The full report of $session.\n');
      final files = [state, '$state.lock', report];
      for (final file in files) {
        File(
          p.joinAll([root, ...p.posix.split(file)]),
        ).setLastModifiedSync(written);
      }
      return files;
    }

    test('once it has observed its session: what assay keeps of the '
        'sessions that are over is removed, and nothing else; it prints '
        'nothing and exits with 0', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      kept(root, 'over', old);
      final others = [
        ...kept(root, 'worked-in', young),
        '${GateReports.directory}/gate-changed.txt',
        '${GateReports.directory}/notes.txt',
      ];
      for (final file in others.skip(3)) {
        writeFile(root, file, 'Kept.\n');
        File(
          p.joinAll([root, ...p.posix.split(file)]),
        ).setLastModifiedSync(old);
      }

      _expectSilent(await _start(root));

      expect(_observationOf(root)?.firstObserved, _now);
      expect(
        _filesBelow(root),
        unorderedEquals([
          '${SessionStore.directory}/s-$_session.json',
          '${SessionStore.directory}/s-$_session.json.lock',
          ...others,
          'lib/a.dart',
        ]),
      );
      expect(_logOf(root), isEmpty);
    });

    test('and keeps its own session, however long ago it was written '
        'for: a session that is resumed is marked as written now, and is '
        'not over to the session that starts after it', () async {
      final root = temporaryDirectory();
      await _start(root, input: _hookInput(session: 'resumed'));
      final resumed = _filesBelow(root);
      for (final file in resumed) {
        File(
          p.joinAll([root, ...p.posix.split(file)]),
        ).setLastModifiedSync(old);
      }

      _expectSilent(
        await _start(
          root,
          input: _hookInput(source: 'resume', session: 'resumed'),
        ),
      );
      _expectSilent(await _start(root, at: _later));

      expect(resumed, hasLength(2));
      expect(_filesBelow(root), containsAll(resumed));
      expect(
        _observationOf(root, 'resumed')?.firstObservedBy,
        SessionObserver.sessionStart,
      );
    });

    test('and is not failed by it: where a directory assay keeps files in '
        'cannot be listed, the session is observed, nothing is removed, '
        'and the hook prints nothing and exits with 0', () async {
      final root = temporaryDirectory();
      final over = kept(root, 'over', old);
      final reports = p.joinAll([
        root,
        ...p.posix.split(GateReports.directory),
      ]);
      Process.runSync('chmod', ['000', reports]);
      addTearDown(() => Process.runSync('chmod', ['755', reports]));

      final run = await _start(root);

      Process.runSync('chmod', ['755', reports]);
      _expectSilent(run);
      expect(_observationOf(root)?.firstObserved, _now);
      expect(_filesBelow(root), containsAll(over));
      expect(_logOf(root), isEmpty);
    }, testOn: '!windows');

    test('only when it has a session to observe: on malformed hook input '
        'nothing is removed', () async {
      final root = temporaryDirectory();
      final over = kept(root, 'over', old);

      _expectSilent(await _start(root, input: '[]'));

      expect(_filesBelow(root), containsAll(over));
    });

    test('and no other hook does: after an edit and at turn end the files '
        'of a session that is over stay', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
        'lib/clean.dart': 'int one() => 1;\n',
      });
      final over = kept(root, 'over', old);

      final afterEdit = await runAssay(
        ['ledger', 'record', ..._asHook],
        CommandEnvironment(
          workingDirectory: root,
          out: StringBuffer(),
          err: StringBuffer(),
          now: () => _now,
          git: hermeticGit,
          readInput: () async => jsonEncode({
            'session_id': _session,
            'hook_event_name': 'PostToolUse',
            'tool_name': 'Write',
            'tool_input': {
              'file_path': p.join(root, 'lib', 'clean.dart'),
              'content': 'int one() => 1;\n',
            },
          }),
        ),
      );
      final gate = await runGate(
        root,
        _asHook,
        input: claudeCodeTurnEndInput(),
      );

      expect(afterEdit, 0);
      expect(gate.exitCode, 0);
      expect(
        SessionLedger.of(SessionStore(root).read(_session)).files,
        isNotEmpty,
      );
      expect(_filesBelow(root), containsAll(over));
    });
  });

  group('session start --agent claude-code prints nothing, exits with 0 '
      'and observes nothing', () {
    test('on malformed hook input, which goes to the log of the hooks '
        'under `.dart_tool/assay/`', () async {
      final root = temporaryDirectory();

      [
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
      ].forEach(_expectSilent);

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
