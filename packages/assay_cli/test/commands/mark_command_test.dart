import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/copied_code.dart';
import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

typedef _Run = ({int exitCode, String out, String err});

final _at = DateTime.utc(2026, 11, 24, 9, 30);

/// Runs the program with [arguments] in [workingDirectory].
Future<_Run> _run(List<String> arguments, String workingDirectory) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(
      workingDirectory: workingDirectory,
      out: out,
      err: err,
      now: () => _at,
      git: hermeticGit,
    ),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}

/// The mark the file at [path], relative to [root], holds.
ProjectMark _markAt(String root, String path) =>
    MarkFile(p.join(root, path)).read().mark;

/// An application with a file that nothing imports: `unused_files` finds
/// it whenever the cross-file checks run.
final Map<String, String> _withUnusedFile = {
  'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
  'analysis_options.yaml': 'include: ${developmentVariantAddress('strict')}\n',
  'bin/main.dart':
      "import 'package:temporary_project/used.dart';\n\n"
      'void main() => used();\n',
  'lib/used.dart': 'void used() {}\n',
  'lib/unused.dart': 'void unused() {}\n',
};

void main() {
  group('mark', () {
    test('writes the mark of the project to the file it is given, says so '
        'and exits with 0', () async {
      final repository = ThrowawayRepository.at(
        await temporaryProject({
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n',
          'lib/a.dart': 'int a = 1;\n',
        }),
      );
      final checkedOut = repository.commit();

      final run = await _run([
        'mark',
        '--out',
        '.dart_tool/assay/mark.json',
      ], repository.root);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      expect(
        run.out,
        'Wrote the mark of the project to `.dart_tool/assay/mark.json`: '
        'commit $checkedOut.\n',
      );
      final mark = _markAt(repository.root, '.dart_tool/assay/mark.json');
      expect(mark.base, ChangeBase.commit(checkedOut));
      expect(mark.crossFile, isNull);
    });

    test('marks a project in no repository', () async {
      final root = temporaryDirectory();

      final run = await _run(['mark', '--out', 'mark.json'], root);

      expect(run.exitCode, 0);
      expect(run.out, contains('no git repository'));
      expect(_markAt(root, 'mark.json').base, isNull);
    });

    test('with --cross-file, keeps the results of the cross-file checks '
        'that stand', () async {
      final root = await temporaryProject(_withUnusedFile);

      final run = await _run([
        'mark',
        '--out',
        'mark.json',
        '--cross-file',
      ], root);

      expect(run.exitCode, 0, reason: run.err);
      expect(run.out, contains('1 whole-project results standing'));
      expect(_markAt(root, 'mark.json').crossFile?.fingerprints, hasLength(1));
    });

    test('with --cross-file, keeps the results of the project-file checks '
        'that stand beside those of the cross-file checks, in the one entry '
        'of the mark', () async {
      final root = await temporaryProject({
        ..._withUnusedFile,
        'android/app/src/main/AndroidManifest.xml':
            '<manifest '
            'xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '  <application android:debuggable="true"/>\n'
            '</manifest>\n',
      });

      final run = await _run([
        'mark',
        '--out',
        'mark.json',
        '--cross-file',
      ], root);
      final checked = await _run(['project-files', '--reporter', 'json'], root);

      expect(run.exitCode, 0, reason: run.err);
      expect(run.out, contains('2 whole-project results standing'));
      final found = [
        for (final violation in jsonObjects(
          jsonObject(jsonDecode(checked.out))['violations'],
        ))
          jsonText(violation['fingerprint']),
      ];
      expect(found, hasLength(1));
      final mark = _markAt(root, 'mark.json').crossFile?.fingerprints;
      expect(mark, hasLength(2));
      expect(mark, containsAll(found));
      expect(
        jsonObject(
          jsonObject(
            jsonDecode(File(p.join(root, 'mark.json')).readAsStringSync()),
          )['parts'],
        ).keys,
        containsAll([CrossFileMark.entry]),
      );
    });

    test('with --cross-file, keeps the duplicated regions that stand, by '
        'the fingerprints that their results have', () async {
      final root = await projectWithCopies({
        'lib/screens/home.dart': summaryLibrary('homeSummary'),
        'lib/screens/detail.dart': summaryLibrary('detailSummary'),
      });

      final run = await _run([
        'mark',
        '--out',
        'mark.json',
        '--cross-file',
      ], root);
      final checked = await _run([
        'cross-file',
        'duplicated_code',
        '--reporter',
        'json',
      ], root);

      expect(run.exitCode, 0, reason: run.err);
      final regions = [
        for (final violation in jsonObjects(
          jsonObject(jsonDecode(checked.out))['violations'],
        ))
          jsonText(violation['fingerprint']),
      ];
      expect(regions, hasLength(2));
      expect(
        _markAt(root, 'mark.json').crossFile?.fingerprints,
        containsAll(regions),
      );
    });

    test('keeps a digest of each shipped file that git ignores, and none of '
        'one it tracks, of an image, of a file the app does not ship, nor '
        'in a project in no repository', () async {
      final files = {
        '.gitignore': '.env\n*.png\nunshipped/\n',
        'pubspec.yaml':
            'name: temporary_project\n'
            'flutter:\n'
            '  assets:\n'
            '    - assets/\n',
        'assets/.env': 'API_SECRET=1\n',
        'assets/logo.png': 'not an image\n',
        'assets/tracked.json': '{}\n',
        'unshipped/.env': 'API_SECRET=2\n',
      };
      final repository = ThrowawayRepository.at(await temporaryProject(files))
        ..commit();
      final elsewhere = await temporaryProject(files);

      final run = await _run(['mark', '--out', 'mark.json'], repository.root);
      await _run(['mark', '--out', 'mark.json'], elsewhere);

      expect(run.exitCode, 0, reason: run.err);
      expect(
        _markAt(repository.root, 'mark.json').ignoredShipped?.digests.keys,
        ['assets/.env'],
      );
      expect(_markAt(elsewhere, 'mark.json').ignoredShipped, isNull);
    });

    test('writes the mark under a configuration in error, and says so on '
        'standard error', () async {
      final root = temporaryDirectory();
      writeFile(root, 'analysis_options.yaml', 'assay: [not, a, map]\n');

      final run = await _run(['mark', '--out', 'mark.json'], root);

      expect(run.exitCode, 0);
      expect(run.err, contains('The configuration is in error'));
      expect(File(p.join(root, 'mark.json')).existsSync(), isTrue);
    });

    test('is a usage error without --out, and with an argument', () async {
      final root = temporaryDirectory();

      final withoutOut = await _run(['mark'], root);
      final withArgument = await _run([
        'mark',
        '--out',
        'mark.json',
        'lib',
      ], root);

      expect(withoutOut.exitCode, 2);
      expect(withoutOut.err, contains('`mark` needs `--out <file>`.'));
      expect(withArgument.exitCode, 2);
      expect(withArgument.err, contains('takes no argument'));
      expect(Directory(root).listSync(), isEmpty);
    });

    test('could not run where the file cannot be written', () async {
      final root = temporaryDirectory();
      Directory(p.join(root, 'mark.json')).createSync();

      final run = await _run(['mark', '--out', 'mark.json'], root);

      expect(run.exitCode, 3);
      expect(run.err, contains('could not write the mark to `mark.json`'));
      expect(run.out, isEmpty);
    });

    test(
      'says in its help that it is run by hand before a piece of work',
      () async {
        final run = await _run(['help', 'mark'], temporaryDirectory());

        expect(
          run.out,
          contains('assay mark --out .dart_tool/assay/mark.json'),
        );
      },
    );
  });
}
