/// What the JSON result of `gate --scope changed --since <mark>` carries for
/// a caller that says what the gate found by itself, from the result
/// alone: the change with a digest of each file, the new suppressions and
/// the growth of the baseline in detail, why a file is not judged, the
/// results of the cross-file checks with whether the mark holds them, the
/// notes and warnings, and the path of the full report, which
/// `--full-report` chooses. Assay's own engine runs for real and the
/// standard analysis command is recorded. Each repository is a throwaway
/// one in a temporary directory outside the project.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _mark = '.dart_tool/assay/mark.json';

const List<String> _sinceTheMark = [
  '--scope',
  'changed',
  '--reporter',
  'json',
  '--since',
  _mark,
];

/// A project in a throwaway repository that ignores what the Dart tools
/// keep, all of it committed, with [files] added or in place of its own.
Future<ThrowawayRepository> _repository([
  Map<String, String> files = const {},
]) async {
  final root = await temporaryProject({
    ...publishablePackage,
    '.gitignore': '.dart_tool/\n',
    'analysis_options.yaml': adoptsCore,
    'lib/changing.dart': assertionFixed,
    'lib/clean.dart': 'int one() => 1;\n',
    ...files,
  });
  return ThrowawayRepository.at(root)..commit();
}

/// Runs `assay mark --out` [_mark] in the project at [root], with [more]
/// arguments.
Future<void> _markIn(String root, [List<String> more = const []]) async {
  final run = await runProgram(root, ['mark', '--out', _mark, ...more]);
  expect(run.exitCode, 0, reason: run.err);
}

/// The SHA-256 digest of the file at [path] in the project at [root].
String _digestOf(String root, String path) =>
    '${sha256.convert(File(p.join(root, path)).readAsBytesSync())}';

/// The field [name] of [result], an object.
Map<String, Object?> _objectIn(Map<String, Object?>? result, String name) =>
    jsonObject(result?[name]);

void main() {
  group('the JSON result of gate --since <mark>', () {
    test('of a gate that passes, names the change: where its files came '
        'from, each changed file with the digest of what it holds, and the '
        'deleted files; with nothing new, the pass of the cross-file checks, '
        "the notes, no warning, and the gate's own path of the full "
        'report', () async {
      final repository = await _repository();
      final root = repository.root;
      await _markIn(root);
      repository
        ..write('lib/clean.dart', 'int two() => 2;\n')
        ..write('README.md', 'A package.\n');
      File(p.join(root, 'lib', 'changing.dart')).deleteSync();

      final run = await runGate(root, _sinceTheMark);

      expect(run.exitCode, 0, reason: run.err);
      final change = _objectIn(run.result, 'change');
      expect(change['from'], contains('of the mark at `$_mark`'));
      expect(change['files'], [
        {'path': 'README.md', 'sha256': _digestOf(root, 'README.md')},
        {'path': 'lib/clean.dart', 'sha256': _digestOf(root, 'lib/clean.dart')},
      ]);
      expect(change['deleted'], ['lib/changing.dart']);
      expect(change['separateRepositories'], isEmpty);
      expect(run.result?['newSuppressions'], isEmpty);
      expect(_objectIn(run.result, 'baselineGrowth'), {
        'entries': isEmpty,
        'records': isEmpty,
      });
      expect(run.result?['crossFilePass'], 'ran');
      expect(
        jsonList(run.result?['notes']).first,
        startsWith('Changed files: from git, compared with the commit'),
      );
      expect(run.result?['warnings'], isEmpty);
      expect(
        _objectIn(run.result, 'report')['path'],
        GateReports.pathOf(scope: ResultScope.changed),
      );
      expect(_objectIn(run.result, 'config')['packagesNotFetched'], isFalse);
    });

    test('of a gate that fails, names each new suppression with its place, '
        'its codes, whether it is justified and its identity, and each file '
        'that is not judged with why', () async {
      final repository = await _repository();
      final root = repository.root;
      await _markIn(root);
      repository
        ..write(
          'lib/changing.dart',
          '// ignore: avoid_non_null_assertion\n$assertion',
        )
        ..write('lib/broken.dart', doesNotCompile);

      final run = await runGate(root, _sinceTheMark);

      expect(run.exitCode, 1);
      expect(run.result?['failedBecause'], contains('compile_error'));
      final [added] = jsonList(run.result?['newSuppressions']);
      expect(jsonObject(added), {
        'file': 'lib/changing.dart',
        'line': 1,
        'column': 1,
        'scope': 'line',
        'codes': ['avoid_non_null_assertion'],
        'justified': false,
        'identity': isA<String>().having((it) => it, 'identity', isNotEmpty),
      });
      final notJudged = {
        for (final file in jsonList(run.result?['files']))
          jsonObject(file)['path']: jsonObject(file)['notJudgedBecause'],
      };
      expect(notJudged, {
        'lib/broken.dart': ['compile_error'],
        'lib/changing.dart': isEmpty,
      });
    });

    test('names the entries the change added to the baseline, each with '
        'its fingerprint, its rule, its file and its growth record', () async {
      final repository = await _repository({'lib/changing.dart': assertion});
      final root = repository.root;
      await _markIn(root);
      final added = await runProgram(root, ['baseline', 'update', '--add']);
      expect(added.exitCode, 0);

      final run = await runGate(root, _sinceTheMark);

      expect(run.exitCode, 1);
      expect(run.result?['failedBecause'], ['baseline_growth']);
      final growth = _objectIn(run.result, 'baselineGrowth');
      final [entry] = jsonList(growth['entries']);
      expect(jsonObject(entry), {
        'fingerprint': matches(RegExp(r'^[0-9a-f]{64}$')),
        'rule': 'avoid_non_null_assertion',
        'file': 'lib/changing.dart',
        'addedIn': 1,
      });
      expect(jsonList(growth['records']), [
        {'seq': 1, 'at': isA<String>(), 'added': 1},
      ]);
    });

    test('gives the same change for two runs in the same state, and another '
        'once a changed file holds something else, so that a caller tells '
        'one state from another', () async {
      final repository = await _repository();
      final root = repository.root;
      await _markIn(root);
      repository.write('lib/changing.dart', assertion);

      final first = await runGate(root, _sinceTheMark);
      final again = await runGate(root, _sinceTheMark);
      repository.write('lib/changing.dart', '$assertion\n');
      final edited = await runGate(root, _sinceTheMark);

      expect(first.exitCode, 1);
      expect(again.result?['change'], first.result?['change']);
      expect(edited.result?['change'], isNot(first.result?['change']));
      expect(violationsOf(edited.result), violationsOf(first.result));
    });

    test('says that the packages are not fetched, and still names the '
        'change, under a configuration in error', () async {
      final repository = await _repository();
      final root = repository.root;
      await _markIn(root);
      repository.write('lib/clean.dart', 'int two() => 2;\n');
      File(p.join(root, '.dart_tool', 'package_config.json')).deleteSync();

      final run = await runGate(root, _sinceTheMark);

      expect(run.exitCode, 2);
      expect(run.result?['failedBecause'], ['configuration_error']);
      expect(_objectIn(run.result, 'config')['packagesNotFetched'], isTrue);
      expect(run.result?['crossFilePass'], 'not_run');
      expect(_objectIn(run.result, 'change')['files'], [
        {'path': 'lib/clean.dart', 'sha256': _digestOf(root, 'lib/clean.dart')},
      ]);
    });

    test('writes the full report where --full-report says, inside the '
        'project or outside it, and names it', () async {
      final repository = await _repository();
      final root = repository.root;
      final outside = Directory.systemTemp.createTempSync('assay_report_');
      addTearDown(() => outside.deleteSync(recursive: true));
      final elsewhere = p.join(outside.resolveSymbolicLinksSync(), 'r.txt');
      await _markIn(root);
      repository.write('lib/changing.dart', assertion);

      final inside = await runGate(root, [
        ..._sinceTheMark,
        '--full-report',
        '.dart_tool/mine/report.txt',
      ]);
      final out = await runGate(root, [
        ..._sinceTheMark,
        '--full-report',
        elsewhere,
      ]);

      expect(
        _objectIn(inside.result, 'report')['path'],
        '.dart_tool/mine/report.txt',
      );
      expect(
        fullReportOf(root, '.dart_tool/mine/report.txt'),
        contains('avoid_non_null_assertion'),
      );
      expect(_objectIn(out.result, 'report')['path'], elsewhere);
      expect(File(elsewhere).readAsStringSync(), contains('Timings: '));
      expect(
        File(
          p.join(root, GateReports.pathOf(scope: ResultScope.changed)),
        ).existsSync(),
        isFalse,
      );
    });

    test('could not run where the full report cannot be written: it exits '
        'with 3 and says why on standard error, and the result it wrote '
        'still says what was judged, with the failure among its warnings, so '
        'that a caller that reads it learns of both', () async {
      final repository = await _repository();
      final root = repository.root;
      await _markIn(root);
      repository.write('lib/changing.dart', assertion);

      final run = await runGate(root, [
        ..._sinceTheMark,
        '--full-report',
        'lib',
      ]);

      expect(run.exitCode, 3);
      expect(
        unbroken(run.err),
        contains('assay could not write the full report to `lib`'),
      );
      expect(run.result?['verdict'], 'fail');
      expect(run.result?['warnings'], [
        startsWith('assay could not write the full report to `lib`: '),
      ]);
    });
  });

  group('the JSON result of gate --since <mark>, with the cross-file '
      'checks,', () {
    test('says for each result of a cross-file check whether the mark '
        'holds it, and that the pass ran', () async {
      final repository = ThrowawayRepository.at(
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
      await _markIn(repository.root, ['--cross-file']);
      repository.write('lib/another.dart', 'void another() {}\n');

      final run = await runGate(repository.root, _sinceTheMark);

      expect(run.result?['crossFilePass'], 'ran');
      final inMark = {
        for (final violation in jsonList(run.result?['violations']))
          if (jsonObject(violation) case {
            'rule': 'unused_files',
            'file': final String file,
            'inMark': final bool held,
          })
            file: held,
      };
      expect(inMark, {'lib/another.dart': false, 'lib/unused.dart': true});
    });
  });

  group('the console report of gate --since <mark>', () {
    test('repeats the options that say what the change is the change since '
        'in what it says to run again', () async {
      final repository = await _repository();
      await _markIn(repository.root);
      repository.write('lib/changing.dart', assertion);

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--since',
        _mark,
      ]);

      expect(run.exitCode, 1);
      expect(
        unbroken(unframed(run.out)),
        contains('then run `assay gate --scope changed --since $_mark` again'),
      );
    });
  });

  group('version --json', () {
    test('gives the version of the program, the result schemas it writes, '
        'the formats of a mark file it reads and the snapshot records it '
        'writes', () async {
      final root = await temporaryProject(const {});

      final run = await runProgram(root, ['version', '--json']);
      final plain = await runProgram(root, ['version']);

      expect(run.exitCode, 0);
      expect(jsonDecode(run.out), {
        'version': assayVersion,
        'resultSchemas': [JsonReporter.schema],
        'markSchemas': ['${MarkFile.format}/${MarkFile.schema}'],
        'snapshotSchemas': ['assay.snapshot/1'],
      });
      expect(JsonReporter.schema, 'assay.result/3');
      expect(plain.out, 'assay $assayVersion\n');
    });
  });
}
