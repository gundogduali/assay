/// The command `gate --scope changed` with `--since <mark file>` and with
/// `--base <commit>`: the change under judgement is the change since a mark
/// that `assay mark` wrote, or since a commit, with no session of an agent.
/// Assay's own engine runs for real and the standard analysis command is
/// recorded. Each repository is a throwaway one in a temporary directory
/// outside the project.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _mark = '.dart_tool/assay/mark.json';

const _changed = ['--scope', 'changed', '--reporter', 'json'];

const List<String> _sinceTheMark = [..._changed, '--since', _mark];

/// The root options file of a project that adopts the core preset and
/// switches the rule `avoid_dynamic` off.
const _dynamicOff = '${adoptsCore}assay:\n  rules:\n    avoid_dynamic: false\n';

/// A project in a throwaway repository that ignores what the Dart tools
/// keep, all of it committed: a blocking violation of a rule of assay in
/// `lib/untouched.dart` and none in `lib/changing.dart` and
/// `lib/clean.dart`, with [files] added or in place of those.
Future<ThrowawayRepository> _repository([
  Map<String, String> files = const {},
]) async {
  final root = await temporaryProject({
    ...publishablePackage,
    '.gitignore': '.dart_tool/\n',
    'analysis_options.yaml': adoptsCore,
    'lib/changing.dart': assertionFixed,
    'lib/untouched.dart': assertion,
    'lib/clean.dart': 'int one() => 1;\n',
    ...files,
  });
  return ThrowawayRepository.at(root)..commit();
}

/// Runs `assay mark --out` [_mark] in the project at [root], with
/// [more] arguments, and expects it to write the mark.
Future<void> _markIn(String root, [List<String> more = const []]) async {
  final run = await runProgram(root, ['mark', '--out', _mark, ...more]);
  expect(run.err, isEmpty);
  expect(run.exitCode, 0);
}

/// Runs `assay baseline update --add` in the project at [root].
Future<void> _addToBaseline(String root) async {
  final run = await runProgram(root, ['baseline', 'update', '--add']);
  expect(run.exitCode, 0);
}

/// Writes the baseline of the project at [root] with an entry more, as an
/// edit of the file writes it: one of `lib/clean.dart`, which the change
/// does not touch, so that the gate does not judge it and keeps it.
void _addEntryByHand(String root) {
  final file = File(p.join(root, Baseline.fileName));
  final baseline = Baseline.parse(file.readAsStringSync());
  file.writeAsStringSync(
    Baseline(
      growth: baseline.growth,
      entries: [
        ...baseline.entries,
        BaselineEntry(
          fingerprint: Fingerprint(
            rule: 'avoid_non_null_assertion',
            file: 'lib/clean.dart',
            lineDigest: lineDigestOf('int one(int? value) => value!;'),
            ordinal: 0,
          ),
        ),
      ],
    ).toText(),
  );
}

/// Expects [run] to be a usage error that says [what], and to have
/// written no result.
void _expectUsageError(GateRunOutcome run, String what) {
  expect(run.exitCode, 2);
  expect(run.out, isEmpty);
  expect(unbroken(run.err), contains(what));
}

void main() {
  group('gate --scope changed --since <mark>, in a repository,', () {
    test('fails on a blocking violation the change added since the mark, '
        'also once it is committed, and names the commit of the '
        'mark', () async {
      final repository = await _repository();
      final base = repository.currentCommit;
      await _markIn(repository.root);
      repository.write('lib/changing.dart', assertion);

      final run = await runGate(repository.root, _sinceTheMark);
      repository.commit();
      final committed = await runGate(repository.root, _sinceTheMark);
      final console = await runGate(
        repository.root,
        _sinceTheMark.where((argument) => argument != 'json').toList()
          ..remove('--reporter'),
      );

      for (final judged in [run, committed]) {
        expect(judged.exitCode, 1);
        expect(judged.result?['failedBecause'], ['blocking_violation']);
        expect(filesOf(judged.result), ['lib/changing.dart judged changed']);
        expect(violationsOf(judged.result), [
          'blocking assay avoid_non_null_assertion lib/changing.dart:1:35',
        ]);
      }
      expect(
        unbroken(console.out),
        contains(
          'from git, compared with the commit ${base.substring(0, 12)} of '
          'the mark at `$_mark`',
        ),
      );
    });

    test('passes where the change leaves a violation that stood before the '
        'mark as it was', () async {
      final repository = await _repository();
      await _markIn(repository.root);
      repository.write('lib/clean.dart', 'int two() => 2;\n');

      final run = await runGate(repository.root, _sinceTheMark);

      expect(run.err, isEmpty);
      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/clean.dart judged changed']);
    });

    test('takes the baseline before the change from the mark: a baseline '
        'that is not committed and was there at the mark is no growth, an '
        'entry added since is', () async {
      final repository = await _repository();
      await _addToBaseline(repository.root);
      await _markIn(repository.root);

      final unchanged = await runGate(repository.root, _sinceTheMark);
      _addEntryByHand(repository.root);
      final grown = await runGate(repository.root, _sinceTheMark);

      expect(unchanged.exitCode, 0);
      expect(unchanged.result?['failedBecause'], isEmpty);
      expect(grown.exitCode, 1);
      expect(grown.result?['failedBecause'], ['baseline_growth']);
    });

    test('takes the configuration before the change from the mark: a '
        'change of the options file since the mark is listed, and one '
        'before it is not', () async {
      final repository = await _repository();
      repository.write('analysis_options.yaml', _dynamicOff);
      await _markIn(repository.root);

      final unchanged = await runGate(repository.root, _sinceTheMark);
      repository.write('analysis_options.yaml', adoptsCore);
      final changed = await runGate(repository.root, _sinceTheMark);

      expect(unchanged.result?['configurationChanges'], isEmpty);
      expect(changed.exitCode, 0);
      expect(changed.result?['configurationChanges'], [
        {
          'key': 'assay.rules.avoid_dynamic.enabled',
          'before': false,
          'after': true,
        },
      ]);
    });

    test('fails with a usage error that names the mark file, when there '
        'is none', () async {
      final repository = await _repository();

      final run = await runGate(repository.root, _sinceTheMark);

      _expectUsageError(run, 'assay could not read the mark at ');
      expect(run.err, contains('Usage: assay gate [arguments]'));
    });
  });

  group('gate --scope changed --since <mark>, with the cross-file checks,', () {
    /// An application in a throwaway repository with a file that nothing
    /// imports, which `unused_files` finds whenever the checks run.
    Future<ThrowawayRepository> application() async => ThrowawayRepository.at(
      await temporaryProject({
        'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
        '.gitignore': '.dart_tool/\n',
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n',
        'bin/main.dart':
            "import 'package:temporary_project/used.dart';\n\n"
            'void main() => used();\n',
        'lib/used.dart': 'void used() {}\n',
        'lib/unused.dart': 'void unused() {}\n',
      }),
    )..commit();

    test('leaves out of the message a result the mark holds, and hands '
        'over one it does not; the result lists both', () async {
      final repository = await application();
      await _markIn(repository.root, ['--cross-file']);
      repository.write('lib/another.dart', 'void another() {}\n');

      final run = await runGate(repository.root, _sinceTheMark);

      final message = messageOf(run.result).text;
      expect(message, contains('lib/another.dart'));
      expect(message, isNot(contains('lib/unused.dart')));
      expect(
        violationsOf(run.result).where((line) => line.contains('unused_')),
        [
          'advisory cross_file unused_files lib/another.dart:1:1',
          'advisory cross_file unused_files lib/unused.dart:1:1',
        ],
      );
    });

    test('hands over every result where the mark holds no cross-file '
        'mark', () async {
      final repository = await application();
      await _markIn(repository.root);
      repository.write('lib/another.dart', 'void another() {}\n');

      final run = await runGate(repository.root, _sinceTheMark);

      expect(messageOf(run.result).text, contains('lib/unused.dart'));
    });
  });

  group('gate --scope changed --base <commit>,', () {
    test('fails on a blocking violation the change added since the '
        'commit, by any name of it, and passes on one that stood', () async {
      final repository = (await _repository())
        ..write('lib/changing.dart', assertion)
        ..commit()
        ..write('lib/clean.dart', 'int two() => 2;\n');

      final sinceTheFirst = await runGate(repository.root, [
        ..._changed,
        '--base',
        'HEAD~1',
      ]);
      final sinceTheLast = await runGate(repository.root, [
        ..._changed,
        '--base',
        repository.currentCommit,
      ]);

      expect(sinceTheFirst.exitCode, 1);
      expect(filesOf(sinceTheFirst.result), [
        'lib/changing.dart judged changed',
        'lib/clean.dart judged changed',
      ]);
      expect(sinceTheLast.exitCode, 0);
      expect(filesOf(sinceTheLast.result), ['lib/clean.dart judged changed']);
    });

    test('takes the baseline and the configuration before the change from '
        'git at the commit', () async {
      final repository = await _repository();
      final base = repository.currentCommit;
      await _addToBaseline(repository.root);
      repository.write('analysis_options.yaml', _dynamicOff);

      final run = await runGate(repository.root, [..._changed, '--base', base]);

      expect(run.exitCode, 1);
      expect(run.result?['failedBecause'], ['baseline_growth']);
      expect(jsonList(run.result?['configurationChanges']), hasLength(1));
    });

    test('hands over every result of the cross-file checks: no result '
        'stood, as far as the gate knows', () async {
      final repository = ThrowawayRepository.at(
        await temporaryProject({
          'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
          '.gitignore': '.dart_tool/\n',
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n',
          'bin/main.dart': 'void main() {}\n',
          'lib/unused.dart': 'void unused() {}\n',
        }),
      );
      final base = repository.commit();
      repository.write('bin/main.dart', 'void main() {\n}\n');

      final run = await runGate(repository.root, [..._changed, '--base', base]);

      expect(messageOf(run.result).text, contains('lib/unused.dart'));
    });

    test('fails with a usage error for a commit git does not know', () async {
      final repository = await _repository();

      final run = await runGate(repository.root, [
        ..._changed,
        '--base',
        'no-such-commit',
      ]);

      _expectUsageError(
        run,
        'git knows no commit `no-such-commit` in the repository of the '
        'project.',
      );
    });
  });

  group('gate, used wrongly with --since or --base,', () {
    test('fails with a usage error for a mark taken outside a repository: '
        'a list of the changed files is needed', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
        'lib/clean.dart': 'int one() => 1;\n',
      });
      await _markIn(root);

      final run = await runGate(root, _sinceTheMark);

      _expectUsageError(
        run,
        'The mark at `$_mark` was taken where git had nothing to say about '
        'the project, so git cannot say what changed since: a list of the '
        'changed files is needed to judge the change.',
      );
    });

    test('fails with a usage error for --base outside a repository', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
      });

      final run = await runGate(root, [..._changed, '--base', 'HEAD']);

      _expectUsageError(run, 'git has nothing to say about the project');
    });

    test('fails with a usage error for both together, for either with '
        '--session or without --scope changed, and could not run as the '
        'hook of an agent with either', () async {
      final repository = await _repository();
      await _markIn(repository.root);
      final root = repository.root;

      final both = await runGate(root, [..._sinceTheMark, '--base', 'HEAD']);
      final withSession = await runGate(root, [
        ..._sinceTheMark,
        '--session',
        'abc123',
      ]);
      final ofTheProject = await runGate(root, ['--base', 'HEAD']);
      final asHook = await runGate(root, [
        '--agent',
        'claude-code',
        '--since',
        _mark,
      ], input: claudeCodeTurnEndInput(more: {'cwd': root}));

      _expectUsageError(both, '`--since` and `--base` each say what');
      _expectUsageError(withSession, 'and was given `--session` as well.');
      _expectUsageError(ofTheProject, 'belongs to `--scope changed`.');
      // A hook that is wired wrongly could not run: the agent is not
      // held, and the person is shown why.
      expect(asHook.exitCode, 0);
      expect(asHook.out, contains('and was given `--since` as well.'));
    });
  });
}
