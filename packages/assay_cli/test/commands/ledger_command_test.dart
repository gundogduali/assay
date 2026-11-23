@Tags(['processes'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baseline_project.dart' show ProgramOutcome;
import '../support/baselines.dart';
import '../support/compiled_programs.dart';
import '../support/fixtures.dart';
import '../support/throwaway_repository.dart';

final _now = DateTime.utc(2026, 11, 22, 10);

const _session = 'abc123';

/// The input Claude Code gives the hook after the tool [tool] ran on the
/// file at [file] with [toolInput], in the session [_session].
String _hookInput(
  String tool,
  String file,
  Map<String, Object?> toolInput, {
  Map<String, Object?>? toolResponse,
}) => jsonEncode({
  'session_id': _session,
  'transcript_path': '/Users/someone/.claude/projects/p/$_session.jsonl',
  'cwd': p.dirname(file),
  'permission_mode': 'default',
  'hook_event_name': 'PostToolUse',
  'tool_name': tool,
  'tool_input': {'file_path': file, ...toolInput},
  'tool_response': ?toolResponse,
  'tool_use_id': 'toolu_01ABC123',
  'duration_ms': 12,
});

/// The hook input after the agent wrote [content] to the new file at
/// [file].
String _newFile(String file, String content) => _hookInput(
  'Write',
  file,
  {'content': content},
  toolResponse: {'filePath': file, 'type': 'create'},
);

/// A rule that fails the test that judges with it.
final class _NeverJudges extends Rule {
  const _NeverJudges();

  @override
  String get name => 'never_judges';

  @override
  Tier get tier => Tier.blocking;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'The hook after an edit judged a file.';

  @override
  String get howToFix => 'Judge nothing in the hook after an edit.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) {
    fail(
      '`ledger record` judged ${unit.unit.declarations.length} '
      'declarations: ${unit.unit.declarations.whereType<Declaration>()}',
    );
  }
}

/// Runs `ledger record` with [arguments] in the project at [root], as the
/// hook after an edit does, with [input] on standard input.
Future<ProgramOutcome> _record(
  String root,
  String input, {
  List<String> arguments = const ['--agent', 'claude-code'],
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    ['ledger', 'record', ...arguments],
    CommandEnvironment(
      workingDirectory: root,
      out: out,
      err: err,
      rules: RuleRegistry(const [_NeverJudges()]),
      now: () => _now,
      git: hermeticGit,
      readInput: () async => input,
    ),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}

/// The session ledger of the session [session] of the project at [root].
SessionLedger _ledgerOf(String root, [String session = _session]) =>
    SessionLedger.of(SessionStore(root).read(session));

/// The lines of the log of the hook after an edit in the project at
/// [root]; none when there is no log.
List<String> _logOf(String root) {
  final log = File(p.join(root, '.dart_tool', 'assay', 'ledger.log'));
  return log.existsSync() ? log.readAsLinesSync() : const [];
}

/// Every file below [root], by its path relative to it, with forward
/// slashes.
List<String> _filesBelow(String root) => [
  for (final entity in Directory(root).listSync(recursive: true))
    if (entity is File)
      p.posix.joinAll(p.split(p.relative(entity.path, from: root))),
]..sort();

/// Expects that [run] was silent and ended with the exit code 0.
void _expectSilent(ProgramOutcome run) {
  expect(run.exitCode, 0);
  expect(run.out, isEmpty);
  expect(run.err, isEmpty);
}

void main() {
  final programs = CompiledPrograms();

  group('ledger record --agent claude-code, in a project in no '
      'repository,', () {
    test('records an edit in the session ledger of the session the hook '
        'input names, with the suppressions the file held before, prints '
        'nothing and exits with 0', () async {
      final root = temporaryDirectory();
      final file = p.join(root, 'lib', 'a.dart');
      writeFile(
        root,
        'lib/a.dart',
        '// ignore_for_file: unused_element\n'
            '// ignore: assay/avoid_dynamic\n'
            'dynamic a = 2;\n',
      );

      final run = await _record(
        root,
        _hookInput('Edit', file, {
          'old_string': 'int a = 1;',
          'new_string': '// ignore: assay/avoid_dynamic\ndynamic a = 2;',
          'replace_all': false,
        }),
      );

      _expectSilent(run);
      final ledger = _ledgerOf(root);
      expect(ledger.firstObserved, _now);
      expect(
        SessionObservation.of(
          SessionStore(root).read(_session),
        )?.firstObservedBy,
        SessionObserver.afterEdit,
      );
      expect(ledger.baselineMark?.before, const NoBeforeState());
      final touched = ledger.files.single;
      expect(touched.path, 'lib/a.dart');
      expect(touched.firstTouched, _now);
      expect(touched.existedBefore, isTrue);
      expect(
        [
          for (final placed
              in touched.suppressionsBefore ?? const <PlacedSuppression>[])
            placed.suppression.codes.single,
        ],
        ['unused_element'],
      );
      expect(_logOf(root), isEmpty);
    });

    test('records a write of a new file as a file that did not exist, and '
        'a full overwrite as before-state unknown', () async {
      final root = temporaryDirectory();
      final created = p.join(root, 'lib', 'new.dart');
      final overwritten = p.join(root, 'lib', 'old.dart');
      writeFile(root, 'lib/new.dart', 'int n = 1;\n');
      writeFile(root, 'lib/old.dart', 'int o = 2;\n');

      [
        await _record(root, _newFile(created, 'int n = 1;\n')),
        await _record(
          root,
          _hookInput(
            'Write',
            overwritten,
            {'content': 'int o = 2;\n'},
            toolResponse: {'filePath': overwritten, 'type': 'update'},
          ),
        ),
      ].forEach(_expectSilent);

      final source = LedgerChangedFiles.of(root, session: _session);
      expect(source.changedFiles(), ['lib/new.dart', 'lib/old.dart']);
      expect(source.beforeStateOf('lib/new.dart'), const NoBeforeState());
      expect(source.beforeStateOf('lib/old.dart'), const UnknownBeforeState());
    });

    test('writes into the per-session store and nowhere else', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');

      await _record(
        root,
        _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n'),
      );

      expect(_filesBelow(root), [
        '${SessionStore.directory}/s-$_session.json',
        '${SessionStore.directory}/s-$_session.json.lock',
        'lib/a.dart',
      ]);
    });

    test('starts no analysis: it judges with no rule, and needs neither '
        'the packages of the project nor a file that compiles', () async {
      final root = temporaryDirectory();
      const broken = "import 'package:nowhere/none.dart';\nint a = 'text'\n";
      writeFile(root, 'lib/a.dart', broken);

      final run = await _record(
        root,
        _hookInput('Edit', p.join(root, 'lib', 'a.dart'), {
          'old_string': 'int a = 1;',
          'new_string': "int a = 'text'",
        }),
      );

      _expectSilent(run);
      expect(_ledgerOf(root).files.single.suppressionsBefore, isEmpty);
      expect(_logOf(root), isEmpty);
      expect(
        Directory(p.join(root, '.dart_tool', 'assay', 'reports')).existsSync(),
        isFalse,
      );
    });
  });

  group('ledger record --agent claude-code prints nothing, exits with 0 '
      'and records nothing', () {
    test('on malformed hook input, which goes to the log under '
        '.dart_tool/assay/', () async {
      final root = temporaryDirectory();

      [
        await _record(root, ''),
        await _record(root, 'not JSON'),
        await _record(root, '{"session_id": "abc123"}'),
      ].forEach(_expectSilent);

      expect(_ledgerOf(root).firstObserved, isNull);
      final log = _logOf(root);
      expect(log, hasLength(3));
      expect(
        log,
        everyElement(
          startsWith('2026-11-22T10:00:00.000Z ledger record: The hook input '),
        ),
      );
      expect(_filesBelow(root), ['.dart_tool/assay/ledger.log']);
    });

    test('for a tool that is not known to write a file: nothing of the '
        'project is touched, the log included', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');

      final run = await _record(
        root,
        _hookInput('Read', p.join(root, 'lib', 'a.dart'), const {}),
      );

      _expectSilent(run);
      expect(_filesBelow(root), ['lib/a.dart']);
    });

    test('for a file outside the project, apart from observing the '
        'session', () async {
      final root = temporaryDirectory();
      final outside = temporaryDirectory();
      writeFile(outside, 'a.dart', 'int a = 1;\n');

      final run = await _record(
        root,
        _newFile(p.join(outside, 'a.dart'), 'int a = 1;\n'),
      );

      _expectSilent(run);
      final ledger = _ledgerOf(root);
      expect(ledger.files, isEmpty);
      expect(ledger.firstObserved, _now);
      expect(_logOf(root), isEmpty);
    });

    test('when the state of the session cannot be read: it is left as it '
        'is, and the log says why', () async {
      final root = temporaryDirectory();
      const state = '${SessionStore.directory}/s-$_session.json';
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, state, 'not JSON');

      final run = await _record(
        root,
        _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n'),
      );

      _expectSilent(run);
      expect(
        File(p.joinAll([root, ...p.posix.split(state)])).readAsStringSync(),
        'not JSON',
      );
      expect(_logOf(root).single, contains('cannot be read: it is not JSON'));
    });
  });

  group('ledger record --agent claude-code', () {
    test('does not fail on a baseline file that cannot be read: the touch '
        'is recorded, the baseline mark says not known, and the log says '
        'why once', () async {
      final root = temporaryDirectory();
      writeFile(root, Baseline.fileName, 'not a baseline');
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, 'lib/b.dart', 'int b = 1;\n');

      [
        await _record(
          root,
          _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n'),
        ),
        await _record(
          root,
          _newFile(p.join(root, 'lib', 'b.dart'), 'int b = 1;\n'),
        ),
      ].forEach(_expectSilent);

      final ledger = _ledgerOf(root);
      expect(ledger.baselineMark?.before, const UnknownBeforeState());
      expect(
        [for (final file in ledger.files) file.path],
        ['lib/a.dart', 'lib/b.dart'],
      );
      expect(
        _logOf(root).single,
        startsWith(
          '2026-11-22T10:00:00.000Z ledger record: The baseline mark of the '
          'session `$_session` says that the baseline is not known. The '
          'baseline file cannot be read: ',
        ),
      );
    });

    test('takes the baseline mark with the first touch of a session', () async {
      final root = temporaryDirectory();
      final baseline = Baseline(entries: [entryOf(file: 'lib/old.dart')]);
      writeFile(root, Baseline.fileName, baseline.toText());
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');

      await _record(
        root,
        _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n'),
      );
      writeFile(root, Baseline.fileName, Baseline.empty.toText());
      await _record(
        root,
        _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n'),
      );

      expect(
        LedgerChangedFiles.of(root, session: _session).baselineBefore(),
        BeforeText(baseline.toText()),
      );
    });

    test('takes the configuration mark with the first touch of a session: '
        'the options files as they are then, whatever is written to them '
        'afterwards', () async {
      final root = temporaryDirectory();
      const options = 'assay:\n  exclude: ["lib/legacy/**"]\n';
      writeFile(root, 'analysis_options.yaml', options);
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      final address = p.toUri(p.join(root, 'analysis_options.yaml'));

      final first = await _record(
        root,
        _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n'),
      );
      writeFile(root, 'analysis_options.yaml', 'assay:\n  exclude: []\n');
      final second = await _record(
        root,
        _newFile(p.join(root, 'analysis_options.yaml'), 'assay:\n'),
      );

      [first, second].forEach(_expectSilent);
      expect(
        _ledgerOf(root).configurationMark?.before(address),
        const BeforeText(options),
      );
      expect(
        LedgerChangedFiles.of(
          root,
          session: _session,
        ).optionsFileBefore(address, file: 'analysis_options.yaml'),
        const BeforeText(options),
      );
      expect(_logOf(root), isEmpty);
    });

    test('does not fail on an options file that cannot be read: the touch '
        'is recorded, and the configuration mark says that the file could '
        'not be read', () async {
      final root = temporaryDirectory();
      writeFile(root, 'analysis_options.yaml', 'assay:\n  exclude: []\n');
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      final options = p.join(root, 'analysis_options.yaml');
      Process.runSync('chmod', ['000', options]);
      addTearDown(() => Process.runSync('chmod', ['644', options]));

      final run = await _record(
        root,
        _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n'),
      );

      _expectSilent(run);
      expect(_ledgerOf(root).files.single.path, 'lib/a.dart');
      expect(
        _ledgerOf(root).configurationMark?.before(p.toUri(options)),
        const UnreadableBeforeState(),
      );
      expect(_logOf(root), isEmpty);
    }, testOn: '!windows');

    test('in a repository records the session base as well, and the gate '
        'then has the changed files from git', () async {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', '.dart_tool/\n')
        ..write('lib/a.dart', 'int a = 1;\n');
      final checkedOut = repository.commit();
      repository.write('lib/a.dart', 'int a = 2;\n');

      final run = await _record(
        repository.root,
        _hookInput('Edit', p.join(repository.root, 'lib', 'a.dart'), {
          'old_string': 'int a = 1;',
          'new_string': 'int a = 2;',
        }),
      );

      _expectSilent(run);
      final state = SessionStore(repository.root).read(_session);
      final base = SessionBase.of(state);
      expect(base, SessionBase.commit(checkedOut));
      expect(SessionLedger.of(state).files.single.path, 'lib/a.dart');
      expect(
        GitChangedFiles.of(
          repository.root,
          base: base,
          git: hermeticGit,
        )?.changedFiles(),
        ['lib/a.dart'],
      );
    });

    test('loses no record of hook calls that run at the same time, each '
        'given its hook input on standard input', () async {
      final root = temporaryDirectory();
      final signals = temporaryDirectory();
      const hooks = 4;
      String file(int hook) => 'lib/file_$hook.dart';
      String ready(int hook) => p.join(signals, 'ready-$hook');
      final go = p.join(signals, 'go');
      for (var hook = 0; hook < hooks; hook++) {
        writeFile(root, file(hook), 'int a = $hook;\n');
      }
      final recorderProgram = await programs.kernelOf(
        'test/support/ledger_recorder.dart',
      );

      final started = [
        for (var hook = 0; hook < hooks; hook++)
          await Process.start(
            Platform.resolvedExecutable,
            [recorderProgram, root, ready(hook), go],
            workingDirectory: packageRoot(),
            environment: hermeticEnvironment,
            includeParentEnvironment: false,
          ),
      ];
      var running = hooks;
      final runs = Future.wait([
        for (final (hook, process) in started.indexed)
          () async {
            process.stdin.write(
              _newFile(
                p.joinAll([root, ...p.posix.split(file(hook))]),
                'int a = $hook;\n',
              ),
            );
            await process.stdin.close();
            final said = await (
              process.stdout.transform(utf8.decoder).join(),
              process.stderr.transform(utf8.decoder).join(),
            ).wait;
            final exitCode = await process.exitCode;
            running--;
            return (exitCode: exitCode, out: said.$1, err: said.$2);
          }(),
      ]);
      // The hooks start together, once each of them runs.
      bool allReady() => [
        for (var hook = 0; hook < hooks; hook++) File(ready(hook)).existsSync(),
      ].every((isReady) => isReady);
      while (running == hooks && !allReady()) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      File(go).createSync();

      (await runs).forEach(_expectSilent);
      expect(
        [for (final touched in _ledgerOf(root).files) touched.path],
        [for (var hook = 0; hook < hooks; hook++) file(hook)],
      );
      expect(_logOf(root), isEmpty);
    });
  });

  group('ledger record, used wrongly,', () {
    test('says how it is used and exits with 2, as every command, when no '
        'agent is named', () async {
      final root = temporaryDirectory();
      final input = _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n');

      final noAgent = await _record(root, input, arguments: const []);

      expect(noAgent.exitCode, 2);
      expect(noAgent.out, isEmpty);
      expect(noAgent.err, startsWith('`ledger record` needs `--agent`'));
      expect(noAgent.err, contains('Usage: assay ledger record'));
      expect(_filesBelow(root), isEmpty);
    });

    test('never exits with 2 once an agent is named, as the hook of an '
        'agent that it then is: to Claude Code that exit code hands '
        'standard error to the agent. It could not run, says so in one '
        'line and exits with 3', () async {
      final root = temporaryDirectory();
      final input = _newFile(p.join(root, 'lib', 'a.dart'), 'int a = 1;\n');

      final unknownAgent = await _record(
        root,
        input,
        arguments: const ['--agent', 'another'],
      );
      final argument = await _record(
        root,
        input,
        arguments: const ['--agent', 'claude-code', 'lib/a.dart'],
      );
      final unknownOption = await _record(
        root,
        input,
        arguments: const ['--agent=claude-code', '--no-such-option'],
      );

      for (final run in [unknownAgent, argument, unknownOption]) {
        expect(run.exitCode, 3);
        expect(run.out, isEmpty);
        expect(run.err, startsWith('assay could not run: '));
        expect(run.err, isNot(contains('Usage: ')));
        expect(LineSplitter.split(run.err), hasLength(1));
      }
      expect(
        argument.err,
        'assay could not run: `ledger record` takes no argument, and was '
        'given `lib/a.dart`.\n',
      );
      expect(_filesBelow(root), isEmpty);
    });
  });
}
