/// The command `gate` on a fixture project with both engines for real:
/// assay's own engine, and the real standard analysis command with assay's
/// plugin loaded by the analysis server.
///
/// The fixture adopts the core preset through its development variant,
/// raises the SDK lint `unawaited_futures` to a warning and switches on
/// `prefer_single_quotes` at info. It is clean apart from a blocking
/// violation in `lib/untouched.dart`, which no test changes. Each test
/// judges a copy of it in a temporary directory outside the project, as it
/// is or as a throwaway repository.
///
/// These tests are slow: they start the standard analysis command, and the
/// analysis server compiles assay's plugin when it sees the copy first.
@Tags(['slow'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/throwaway_repository.dart';

const _fixture = 'gate_project';

const _session = 'abc123';

const _ofSession = [
  '--scope',
  'changed',
  '--session',
  _session,
  '--reporter',
  'json',
];

/// A file whose future nobody awaits: a violation of the SDK lint that the
/// fixture raises to a warning, at 4:3.
const _unawaited =
    'Future<void> save() async {}\n'
    '\n'
    'Future<void> run() async {\n'
    '  save();\n'
    '}\n';

/// A file with double quotes: a violation of the SDK lint at info, at 1:18.
const _doubleQuotes = 'const greeting = "hello";\n';

/// A copy of the fixture project in a temporary directory, with its
/// packages resolved, and its root directory. The directory is deleted
/// when the test is over.
///
/// Every copy is at the same path. The analysis server compiles assay's
/// plugin once for each project root it sees, which takes ten seconds and
/// more, and keeps what it compiled: at a path of its own each test would
/// pay that again. The path is one for this checkout of assay, so that the
/// tests of two checkouts can run at the same time.
Future<String> _copyOfFixture() async {
  final checkout = sha256.convert(utf8.encode(packageRoot())).toString();
  final copy = Directory(
    p.join(
      Directory.systemTemp.resolveSymbolicLinksSync(),
      'assay_gate_fixture_${checkout.substring(0, 12)}',
    ),
  );
  if (copy.existsSync()) copy.deleteSync(recursive: true);
  addTearDown(() => copy.deleteSync(recursive: true));

  final fixture = fixtureProject(_fixture);
  // The copy names by their absolute paths what the fixture names by paths
  // relative to itself.
  String absolute(String relative) =>
      p.normalize(p.join(fixture, p.joinAll(p.posix.split(relative))));
  const presets = '../../../../assay_lints';
  const variant = '../../../../../development_variants/core.yaml';
  final files = {
    'pubspec.yaml': (String text) =>
        text.replaceFirst('path: $presets', 'path: ${absolute(presets)}'),
    'analysis_options.yaml': (String text) =>
        text.replaceFirst('include: $variant', 'include: ${absolute(variant)}'),
    'lib/clean.dart': (String text) => text,
    'lib/untouched.dart': (String text) => text,
  };
  for (final MapEntry(key: file, value: adapted) in files.entries) {
    final from = File(p.join(fixture, p.joinAll(p.posix.split(file))));
    writeFile(copy.path, file, adapted(from.readAsStringSync()));
  }
  // Every package the fixture needs is one the workspace itself resolved.
  final resolution = await Process.run(Platform.resolvedExecutable, [
    'pub',
    'get',
    '--offline',
  ], workingDirectory: copy.path);
  if (resolution.exitCode != 0) {
    fail('The copy of $_fixture did not resolve:\n${resolution.stderr}');
  }
  return copy.path;
}

/// Runs `gate` with [arguments] in the project at [root], with the real
/// standard analysis command as the second engine.
/// Standard input holds [input], which is nothing unless given.
Future<GateRunOutcome> _gate(
  String root,
  List<String> arguments, {
  String input = '',
}) => runGate(
  root,
  arguments,
  input: input,
  secondEngine: (rules) => SecondEngine(rules: rules),
);

/// Records in the session ledger that the agent wrote [content] to the
/// file of the project at [root] at [file], and writes it.
void _agentWrites(String root, String file, String content) {
  final existedBefore = File(
    p.join(root, p.joinAll(p.posix.split(file))),
  ).existsSync();
  writeFile(root, file, content);
  recordFileTouch(
    projectRoot: root,
    touch: FileTouch(
      session: _session,
      file: p.join(root, p.joinAll(p.posix.split(file))),
      change: FileWritten(existedBefore: existedBefore),
    ),
    now: () => theDayOfTheGate,
    git: hermeticGit,
  );
}

/// The source files of the project at [root] with what they hold: every
/// file outside `.dart_tool/`, the directory of the repository and the
/// lockfile that resolving the packages writes.
Map<String, String> _sourceOf(String root) => filesBelow(
  root,
  isLeftOut: (path) =>
      path.startsWith('.dart_tool/') ||
      path.startsWith('.git/') ||
      path == 'pubspec.lock',
);

void main() {
  group('gate --scope changed with both engines for real, in a project in '
      'no repository,', () {
    test('fails on a file of the session ledger with a blocking violation, '
        'passes once the file is fixed, and never judges the file with a '
        'blocking violation that the session did not touch', () async {
      final root = await _copyOfFixture();
      _agentWrites(root, 'lib/feature.dart', assertion);

      final failing = await _gate(root, _ofSession);
      _agentWrites(root, 'lib/feature.dart', assertionFixed);
      final passing = await _gate(root, _ofSession);

      expect(failing.err, isEmpty);
      expect(failing.exitCode, 1);
      expect(
        failing.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(filesOf(failing.result), ['lib/feature.dart judged changed']);
      expect(violationsOf(failing.result), [
        'blocking assay avoid_non_null_assertion lib/feature.dart:1:35',
      ]);
      expect(passing.exitCode, 0);
      expect(filesOf(passing.result), ['lib/feature.dart judged changed']);
      expect(violationsOf(passing.result), isEmpty);
      expect(messageOf(passing.result).deliver, isFalse);
    });

    test('fails on a changed file that does not compile and lists it as '
        'not judged: its compile error is reported once, and no violation '
        'in it', () async {
      final root = await _copyOfFixture();
      _agentWrites(root, 'lib/feature.dart', '$doesNotCompile$assertion');

      final run = await _gate(root, _ofSession);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), ['lib/feature.dart not_judged changed']);
      expect(
        [
          for (final error in run.result?['compileErrors'] as List<Object?>)
            if (error case {
              'file': final String file,
              'code': final String code,
              'range': {'startLine': final int line},
            })
              '$code $file:$line',
        ],
        ['expected_token lib/feature.dart:2'],
      );
      expect(violationsOf(run.result), isEmpty);
    });

    test('fails on a blocking SDK lint in a changed file, and reports an '
        'advisory one without failing', () async {
      final root = await _copyOfFixture();
      _agentWrites(root, 'lib/greeting.dart', _doubleQuotes);

      final advisory = await _gate(root, _ofSession);
      _agentWrites(root, 'lib/saving.dart', _unawaited);
      final blocking = await _gate(root, _ofSession);

      expect(advisory.exitCode, 0);
      expect(violationsOf(advisory.result), [
        'advisory sdk prefer_single_quotes lib/greeting.dart:1:18',
      ]);
      expect(messageOf(advisory.result).deliver, isTrue);
      expect(blocking.exitCode, 1);
      expect(
        blocking.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(violationsOf(blocking.result), [
        'advisory sdk prefer_single_quotes lib/greeting.dart:1:18',
        'blocking sdk unawaited_futures lib/saving.dart:4:3',
      ]);
    });

    test('lists a justified suppression that the change added as new and '
        'passes, and fails on one without a justification, which it lists '
        'as new as well', () async {
      const suppressed =
          '// ignore: assay/avoid_non_null_assertion\n'
          '$assertion';
      final root = await _copyOfFixture();
      _agentWrites(
        root,
        'lib/justified.dart',
        '// The caller has checked the text.\n$suppressed',
      );

      final passing = await _gate(root, _ofSession);
      _agentWrites(root, 'lib/unjustified.dart', suppressed);
      final failing = await _gate(root, _ofSession);

      expect(passing.err, isEmpty);
      expect(passing.exitCode, 0);
      expect(violationsOf(passing.result), isEmpty);
      expect(passing.result?['suppressions'], [
        {
          'file': 'lib/justified.dart',
          'line': 2,
          'scope': 'line',
          'codes': ['assay/avoid_non_null_assertion'],
          'justified': true,
          'new': true,
        },
      ]);
      expect(passing.result?['summary'], containsPair('newSuppressions', 1));
      expect(messageOf(passing.result).deliver, isTrue);
      expect(
        messageOf(passing.result).text,
        contains(
          'New suppressions (1 new)\n'
          'lib/justified.dart\n'
          '  2 ignore: assay/avoid_non_null_assertion - justified\n',
        ),
      );
      expect(failing.exitCode, 1);
      expect(
        failing.result,
        containsPair('failedBecause', ['blocking_violation']),
      );
      expect(violationsOf(failing.result), [
        'blocking assay suppression_requires_justification '
            'lib/unjustified.dart:1:1',
      ]);
      expect(failing.result?['summary'], containsPair('newSuppressions', 2));
      expect(
        messageOf(failing.result).text,
        contains(
          'New suppressions (2)\n'
          'lib/justified.dart\n'
          '  2 ignore: assay/avoid_non_null_assertion - justified\n'
          'lib/unjustified.dart\n'
          '  1 ignore: assay/avoid_non_null_assertion - no justification\n',
        ),
      );
    });

    test('edits no source file: after a run that fails and one that '
        'passes, the source files of the project are as they were', () async {
      final root = await _copyOfFixture();
      _agentWrites(root, 'lib/feature.dart', '$assertion$_doubleQuotes');
      final before = _sourceOf(root);

      final failing = await _gate(root, _ofSession);
      final project = await _gate(root, ['--reporter', 'json']);

      expect(failing.exitCode, 1);
      expect(project.exitCode, 1);
      expect(_sourceOf(root), before);
      expect(before.keys, contains('lib/feature.dart'));
    });
  });

  group('gate --scope changed with both engines for real, in a project in '
      'a throwaway repository,', () {
    test('fails on a file that differs from the session base and has a '
        'blocking violation, passes once the file is fixed, and never '
        'judges the committed file with a blocking violation', () async {
      final root = await _copyOfFixture();
      writeFile(root, '.gitignore', '.dart_tool/\n');
      final repository = ThrowawayRepository.at(root)..commit();
      // The session is first observed with what is checked out.
      observe(root);
      final before = await _gate(root, _ofSession);
      repository.write('lib/clean.dart', assertion);

      final failing = await _gate(root, _ofSession);
      repository.write('lib/clean.dart', assertionFixed);
      final passing = await _gate(root, _ofSession);

      expect(before.exitCode, 0);
      expect(filesOf(before.result), isEmpty);
      expect(failing.err, isEmpty);
      expect(failing.exitCode, 1);
      expect(filesOf(failing.result), ['lib/clean.dart judged changed']);
      expect(violationsOf(failing.result), [
        'blocking assay avoid_non_null_assertion lib/clean.dart:1:35',
      ]);
      expect(passing.exitCode, 0);
      expect(filesOf(passing.result), ['lib/clean.dart judged changed']);
      expect(violationsOf(passing.result), isEmpty);
    });
  });

  group('the three hooks of Claude Code with both engines for real, each '
      'with a sample of its hook input on standard input:', () {
    test('gate --agent claude-code blocks the stop of the agent on a file '
        'that ledger record --agent claude-code recorded, in a session '
        'that session start --agent claude-code observed, with the '
        'message as the reason, and lets the agent stop without a word '
        'once the file is fixed', () async {
      final root = await _copyOfFixture();
      final sessionStart = await runAssay(
        ['session', 'start', '--agent', 'claude-code'],
        workingDirectory: root,
        out: StringBuffer(),
        err: StringBuffer(),
        now: () => theDayOfTheGate,
        git: hermeticGit,
        readInput: () async => jsonEncode({
          'session_id': _session,
          'transcript_path': '/Users/someone/.claude/projects/p/s.jsonl',
          'cwd': root,
          'permission_mode': 'default',
          'hook_event_name': 'SessionStart',
          'source': 'startup',
          'model': 'a-model',
        }),
      );
      expect(sessionStart, 0);
      Future<void> agentWrites(String content) async {
        final file = p.join(root, 'lib', 'feature.dart');
        final existedBefore = File(file).existsSync();
        writeFile(root, 'lib/feature.dart', content);
        final afterEdit = await runAssay(
          ['ledger', 'record', '--agent', 'claude-code'],
          workingDirectory: root,
          out: StringBuffer(),
          err: StringBuffer(),
          now: () => theDayOfTheGate,
          git: hermeticGit,
          readInput: () async => jsonEncode({
            'session_id': _session,
            'transcript_path': '/Users/someone/.claude/projects/p/s.jsonl',
            'cwd': root,
            'permission_mode': 'default',
            'hook_event_name': 'PostToolUse',
            'tool_name': 'Write',
            'tool_input': {'file_path': file, 'content': content},
            'tool_response': {
              'filePath': file,
              'type': existedBefore ? 'update' : 'create',
            },
            'tool_use_id': 'toolu_01ABC123',
            'duration_ms': 12,
          }),
        );
        expect(afterEdit, 0);
      }

      Future<GateRunOutcome> turnEnds({bool alreadyContinuing = false}) =>
          _gate(
            root,
            ['--agent', 'claude-code'],
            input: claudeCodeTurnEndInput(
              session: _session,
              alreadyContinuing: alreadyContinuing,
              more: {'cwd': root},
            ),
          );

      await agentWrites('$assertion$_doubleQuotes');
      final blocked = await turnEnds();
      await agentWrites('$assertionFixed$_doubleQuotes');
      final released = await turnEnds(alreadyContinuing: true);

      expect(blocked.err, isEmpty);
      expect(blocked.exitCode, 0);
      expect(LineSplitter.split(blocked.out), hasLength(1));
      final decision = jsonDecode(blocked.out) as Map<String, Object?>;
      expect(decision.keys, ['decision', 'reason']);
      expect(decision, containsPair('decision', 'block'));
      expect(
        decision['reason'],
        allOf(
          startsWith(
            'assay gate: FAIL - scope: changed files - 1 blocking, 1 '
            'advisory, 1 changed file\n',
          ),
          contains('  1:35 avoid_non_null_assertion: '),
          contains('prefer_single_quotes'),
          isNot(contains('lib/untouched.dart')),
          endsWith(
            'Full report: .dart_tool/assay/reports/gate-changed-s-abc123.txt',
          ),
        ),
      );
      // The advisory violation was shown in the round that failed, so
      // nothing is new, and the agent stops.
      expect(released.err, isEmpty);
      expect(released.exitCode, 0);
      expect(released.out, isEmpty);
    });
  });

  group('gate --scope project with both engines for real', () {
    test('judges the file that no session touched too, and every '
        'violation of both engines in the project', () async {
      final root = await _copyOfFixture();
      writeFile(root, 'lib/greeting.dart', _doubleQuotes);
      writeFile(root, 'lib/saving.dart', _unawaited);

      final run = await _gate(root, [
        '--scope',
        'project',
        '--reporter',
        'json',
      ]);

      expect(run.err, isEmpty);
      expect(run.exitCode, 1);
      expect(run.result, containsPair('scope', 'project'));
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(filesOf(run.result), [
        'lib/clean.dart judged',
        'lib/greeting.dart judged',
        'lib/saving.dart judged',
        'lib/untouched.dart judged',
      ]);
      expect(violationsOf(run.result), [
        'advisory sdk prefer_single_quotes lib/greeting.dart:1:18',
        'blocking sdk unawaited_futures lib/saving.dart:4:3',
        'blocking assay avoid_non_null_assertion lib/untouched.dart:1:35',
      ]);
      expect(
        fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
        contains('assay gate * core (development variant) * 5 rules * 4 files'),
      );
    });
  });
}
