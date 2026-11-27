import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('project-files, on an application with a manifest and assets,', () {
    late String project;

    setUpAll(() async {
      project = await temporaryProject(_project);
    });

    test('exits with 0 whatever it finds and writes the result schema with '
        'the command project-files, the advisory result of the manifest '
        'whose release build can be debugged, the checks it ran, what they '
        'read and the time it took', () async {
      final run = await _run(['project-files', '--reporter', 'json'], project);

      final result = jsonObject(jsonDecode(run.out));
      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['command'], 'project-files');
      expect(result['scope'], 'project');
      expect(result['verdict'], 'pass');
      expect(result['failedBecause'], isEmpty);
      expect(jsonObject(result['summary'])['projectFile'], 1);
      final violation = jsonObjects(result['violations']).single;
      expect(violation['rule'], 'debuggable_app');
      expect(violation['source'], 'project_file');
      expect(violation['tier'], 'advisory');
      expect(result.containsKey('crossFileChecks'), isFalse);
      expect(result.containsKey('assetChecks'), isFalse);
      final report = jsonObject(result['projectFileChecks']);
      expect(report['checks'], [
        for (final name in ProjectFileChecks(Engine(rules: ruleRegistry)).names)
          {'name': name, 'status': 'ran'},
      ]);
      expect(jsonInt(report['filesRead']), greaterThanOrEqualTo(0));
      expect(jsonInt(report['milliseconds']), greaterThanOrEqualTo(0));
    });

    test('prints on the console the checks that ran and what they read, and '
        'passes', () async {
      final run = await _run(['project-files'], project);

      expect(run.exitCode, 0);
      expect(
        rowsOfBox(run.out, 'assay project-files').first,
        'Preset  strict (development variant)',
      );
      expect(
        rowsOfBox(run.out, 'ok PASS').single,
        matches(RegExp(r'^0 blocking \* \d+ advisory \* \d+ of \d+ files?$')),
      );
      expect(
        run.out,
        matches(
          RegExp(
            r'-\+\n'
            r'The project-file checks read (no file|\d+ files?) and took '
            r'\d+\.\d s\.\n$',
          ),
        ),
      );
      expect(nonAsciiIn(run.out), isEmpty);
      expect(widestLine(run.out), 100);
    });

    test('ends with a usage error on a name that is not one of the checks, '
        'and writes no result', () async {
      final run = await _run(['project-files', 'debuggable'], project);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        run.err,
        startsWith(
          'assay has no project-file check named `debuggable`. The checks '
          'are: ',
        ),
      );
    });

    test('runs a check it names, and shows a result of a whole file with no '
        'place', () async {
      final shipping = await temporaryProject({
        ..._project,
        'assets/release.jks': 'key store',
        'assets/.env': 'API_SECRET=Q7vX2mLp9sKd4RtZwB\n',
      });

      final run = await _run([
        'project-files',
        'secret_in_shipped_file',
      ], shipping);

      expect(run.exitCode, 0, reason: run.err);
      final rows = rowsOfBox(run.out, 'Violations');
      expect(
        rows,
        containsAllInOrder([
          '!  1:12  secret_in_shipped_file  advisory',
          startsWith(
            "         This is a secret bound to 'API_SECRET' in a file the app "
            'ships:',
          ),
          '!  -     secret_in_shipped_file  advisory',
          startsWith(
            '         This is a key store, shipped as an asset: whoever has '
            'the app has the keys',
          ),
        ]),
      );
      expect(
        rowsOfBox(run.out, 'Checks'),
        contains('secret_in_shipped_file  advisory      2'),
      );
    });

    test('is listed among the commands of the program', () async {
      final run = await _run(['--help'], project);

      expect(
        run.out,
        contains(
          '  project-files   Runs the project-file checks on the files the '
          'app ships or is built with.\n',
        ),
      );
    });

    test('is apart from cross-file and assets, which name no project-file '
        'check', () async {
      for (final command in ['cross-file', 'assets']) {
        final run = await _run([command, '--reporter', 'json'], project);

        final result = jsonObject(jsonDecode(run.out));
        expect(result.containsKey('projectFileChecks'), isFalse);
        expect([
          for (final violation in jsonObjects(result['violations']))
            violation['source'],
        ], isNot(contains('project_file')));
      }
    });
  });

  test('project-files exits with 2 and runs nothing on a configuration '
      'error', () async {
    final project = await temporaryProject({
      ..._project,
      'analysis_options.yaml':
          'include: ${developmentVariantAddress('strict')}\n'
          '\n'
          'assay:\n'
          '  project_files:\n'
          '    debuggable: false\n',
    });

    final run = await _run(['project-files', '--reporter', 'json'], project);

    final result = jsonObject(jsonDecode(run.out));
    expect(run.exitCode, 2);
    expect(mismatches(result, readResultSchema()), isEmpty);
    expect(result['failedBecause'], ['configuration_error']);
    expect(result['files'], isEmpty);
    expect(result['violations'], isEmpty);
    expect(jsonObject(result['projectFileChecks'])['checks'], isEmpty);
  });
}

/// An application with an Android manifest whose release build can be
/// debugged, and a declared asset that its code names.
final Map<String, String> _project = {
  'pubspec.yaml': '''
name: temporary_project
publish_to: none
flutter:
  assets:
    - assets/
''',
  'analysis_options.yaml': 'include: ${developmentVariantAddress('strict')}\n',
  'android/app/src/main/AndroidManifest.xml':
      '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
      '  <application android:debuggable="true"/>\n'
      '</manifest>\n',
  'assets/logo.png': 'x',
  'lib/main.dart': "void main() => print('assets/logo.png');\n",
};

typedef _Run = ({int exitCode, String out, String err});

/// Runs the command-line program with [arguments] in [workingDirectory].
Future<_Run> _run(List<String> arguments, String workingDirectory) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(workingDirectory: workingDirectory, out: out, err: err),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
