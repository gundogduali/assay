/// The project-file checks in the gate, in the baseline and on a change
/// since a mark that holds the whole-project results that stood: they run
/// in every judgement of the gate, whatever the change holds, and their
/// results are whole-project results, advisory, through the baseline, and
/// made by a change only where it touched their file. assay's own engine
/// runs for real and the standard analysis command is recorded. Each
/// project is a temporary one, in a throwaway repository or in none,
/// outside the project. `check` runs none of them.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/listed_change.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _manifest = 'android/app/src/main/AndroidManifest.xml';

const _infoPlist = 'ios/Runner/Info.plist';

const _env = 'assets/config/.env';

const _mark = '.dart_tool/assay/mark.json';

/// A line of `.env` that binds a secret to a credential name: one of no
/// provider's format, made when the test runs.
String _secretLine(String name) => '$name=${'q8Zr2vLx' * 2}\n';

/// The pubspec of an application that ships the files of `assets/config/`.
const _pubspec =
    'name: temporary_project\n'
    'publish_to: none\n'
    'flutter:\n'
    '  assets:\n'
    '    - assets/config/\n';

/// An `Info.plist` that lets the app load any page over plain HTTP.
const _arbitraryLoads =
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<plist version="1.0">\n'
    '<dict>\n'
    '  <key>NSAppTransportSecurity</key>\n'
    '  <dict>\n'
    '    <key>NSAllowsArbitraryLoads</key>\n'
    '    <true/>\n'
    '  </dict>\n'
    '</dict>\n'
    '</plist>\n';

/// An application in no repository with a blocking violation of a rule of
/// assay in `lib/violating.dart`, and files that each project-file check
/// reports: a secret bound to a credential name in a dot file of a
/// declared asset directory, a manifest whose release build can be
/// debugged, backs up its data, allows clear text and exports a service to
/// any app, and an `Info.plist` that lets the app load any page over plain
/// HTTP.
Future<String> _project({String options = ''}) => temporaryProject({
  'pubspec.yaml': _pubspec,
  'analysis_options.yaml': '$adoptsCore$options',
  'lib/violating.dart': assertion,
  'lib/main.dart':
      "import 'violating.dart';\n"
      '\n'
      'void main() => print(lengthOf(<String?>[null].first));\n',
  _env: _secretLine('API_SECRET'),
  _manifest:
      '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
      '  <application android:debuggable="true" android:allowBackup="true"\n'
      '      android:usesCleartextTraffic="true">\n'
      '    <service android:name=".Sync" android:exported="true"/>\n'
      '  </application>\n'
      '</manifest>\n',
  _infoPlist: _arbitraryLoads,
});

/// The results of the project-file checks in [_project].
const _ofEveryCheck = [
  'advisory project_file debuggable_app $_manifest:2:16',
  'advisory project_file app_backup_allowed $_manifest:2:42',
  'advisory project_file cleartext_traffic_allowed $_manifest:3:7',
  'advisory project_file exported_component_without_permission '
      '$_manifest:4:35',
  'advisory project_file secret_in_shipped_file $_env:1:12',
  'advisory project_file cleartext_traffic_allowed $_infoPlist:6:5',
];

/// The manifest of an app whose release build can be debugged, each
/// attribute of its application on a line of its own, with [more] of them
/// after the first.
String _androidManifest({String more = ''}) =>
    '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '  <application\n'
    '      android:debuggable="true"\n'
    '$more'
    '      android:label="shop">\n'
    '  </application>\n'
    '</manifest>\n';

/// An application, which ignores what the Dart tools keep, whose manifest
/// can be debugged, whose `Info.plist` lets it load any page over plain
/// HTTP and which ships a secret in a `.env` of a declared directory.
Future<String> _app() => temporaryProject({
  '.gitignore': '.dart_tool/\n',
  'pubspec.yaml': _pubspec,
  'analysis_options.yaml': adoptsCore,
  'lib/main.dart': "void main() => print('shop');\n",
  _env: _secretLine('API_SECRET'),
  _manifest: _androidManifest(),
  _infoPlist: _arbitraryLoads,
});

/// The attribute that allows clear text, on a line of its own.
const _clearText = '      android:usesCleartextTraffic="true"\n';

/// The sources of the violations of the JSON result [out].
List<Object?> _sourcesIn(String out) => [
  for (final violation in jsonObjects(
    jsonObject(jsonDecode(out))['violations'],
  ))
    violation['source'],
];

/// The results of the project-file checks in [result].
List<String> _ofProjectFiles(Map<String, Object?>? result) => [
  for (final violation in violationsOf(result))
    if (violation.contains(' project_file ')) violation,
];

/// Whether each whole-project result of [result], a result of the gate on
/// a change, stood in the mark, by its rule and place, as
/// `debuggable_app android/app/src/main/AndroidManifest.xml:3`.
Map<String, bool> _inMarkOf(Map<String, Object?>? result) => {
  for (final violation in jsonObjects(result?['violations']))
    if (violation case {
      'source': 'project_file' || 'cross_file',
      'rule': final String rule,
      'file': final String file,
      'range': {'startLine': final int line},
      'inMark': final bool held,
    })
      '$rule $file:$line': held,
};

/// The rules of the entries of the baseline of the project at [root].
List<String> _entriesOf(String root) => [
  for (final entry in Baseline.parse(
    File(p.join(root, Baseline.fileName)).readAsStringSync(),
  ).entries)
    entry.rule,
]..sort();

/// Runs `gate` with [arguments] and the JSON reporter in the project at
/// [root], and expects it to pass.
Future<Map<String, Object?>?> _passingGate(
  String root,
  List<String> arguments,
) async {
  final run = await runGate(root, [...arguments, '--reporter', 'json']);
  expect(run.exitCode, 0, reason: run.err);
  expect(run.result?['verdict'], 'pass');
  return run.result;
}

/// Runs the program with [arguments] in the project at [root], and expects
/// it to exit with 0.
Future<void> _program(String root, List<String> arguments) async {
  final run = await runProgram(root, arguments);
  expect(run.exitCode, 0, reason: run.err);
}

void main() {
  group('the project-file checks in the judgement of the project', () {
    test('list the result of each check as advisory, in the result and the '
        'full report, and fail nothing: the gate fails on the blocking '
        'violation of a rule alone', () async {
      final root = await _project();

      final run = await runGate(root, ['--reporter', 'json']);

      expect(run.exitCode, 1);
      expect(run.result?['failedBecause'], ['blocking_violation']);
      expect(_ofProjectFiles(run.result), _ofEveryCheck);
      expect(jsonObject(run.result?['summary'])['projectFile'], 6);
      expect(run.result?['crossFilePass'], 'ran');
      expect(
        fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
        allOf(
          contains('| $_manifest  4 violations '),
          contains('debuggable_app'),
          matches(RegExp(r'\* project-file checks \d+\.\d s \*')),
        ),
      );
    });

    test('baseline update --add records each result, the gate then knows '
        'them, and baseline update removes the entry of one no longer '
        'found', () async {
      final root = await _project();

      await _program(root, ['baseline', 'update', '--add']);
      final added = _entriesOf(root);
      final known = await runGate(root, ['--reporter', 'json']);
      File(
        p.join(root, _infoPlist),
      ).writeAsStringSync(_arbitraryLoads.replaceFirst('<true/>', '<false/>'));
      await _program(root, ['baseline', 'update']);

      expect(added, [
        'app_backup_allowed',
        'avoid_non_null_assertion',
        'cleartext_traffic_allowed',
        'cleartext_traffic_allowed',
        'debuggable_app',
        'exported_component_without_permission',
        'secret_in_shipped_file',
      ]);
      expect(known.exitCode, 0, reason: known.err);
      expect(jsonObject(known.result?['summary'])['inBaseline'], 7);
      expect(_entriesOf(root), [
        for (final (index, rule) in added.indexed)
          if (index != 2) rule,
      ]);
    });

    test('run none of them where every check is switched off, in the gate '
        'and in the baseline', () async {
      final root = await _project(
        options: [
          'assay:',
          '  project_files:',
          for (final check in ProjectFileCheck.values)
            '    ${check.key}: false',
          '',
        ].join('\n'),
      );

      final run = await runGate(root, ['--reporter', 'json']);
      await runProgram(root, ['baseline', 'update', '--add']);

      expect(_sourcesIn(run.out), everyElement('assay'));
      expect(
        fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
        contains('* project-file checks not run *'),
      );
      expect(_entriesOf(root), ['avoid_non_null_assertion']);
    });

    test('are not run by check', () async {
      final root = await _project();

      final check = await runProgram(root, [
        'check',
        '--no-baseline',
        '--reporter',
        'json',
      ]);

      expect(check.exitCode, 1);
      expect(_sourcesIn(check.out), ['assay']);
      expect(
        jsonObject(jsonDecode(check.out)),
        isNot(contains('projectFileChecks')),
      );
    });
  });

  group('the project-file checks on a change since a mark that holds the '
      'whole-project results, in a repository,', () {
    late ThrowawayRepository repository;

    setUp(() async {
      repository = ThrowawayRepository.at(await _app())..commit();
      await _program(repository.root, ['mark', '--out', _mark, '--cross-file']);
    });

    Future<Map<String, Object?>?> ofTheChange() =>
        _passingGate(repository.root, ['--scope', 'changed', '--since', _mark]);

    test('give a change of the manifest alone the result it made, as not in '
        'the mark, and every result of the platform files that stood as in '
        'it, with no cross-file pass; a shipped file the change did not '
        'touch is not read', () async {
      repository.write(_manifest, _androidManifest(more: _clearText));

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:3': true,
        'cleartext_traffic_allowed $_manifest:4': false,
        'cleartext_traffic_allowed $_infoPlist:6': true,
      });
      expect(result?['crossFilePass'], 'not_run');
      expect(jsonObject(result?['summary'])['advisory'], 3);
    });

    test('give a change of a Dart file the results of both kinds, the '
        'project-file ones as in the mark', () async {
      repository.write('lib/unused.dart', 'void unused() {}\n');

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'unused_files lib/unused.dart:1': false,
        'debuggable_app $_manifest:3': true,
        'cleartext_traffic_allowed $_infoPlist:6': true,
      });
      expect(result?['crossFilePass'], 'ran');
    });

    test('keep a result of a file the change edited as in the mark where '
        'the mark holds it', () async {
      repository.write(
        _env,
        '# The keys of the service.\n${_secretLine('API_SECRET')}',
      );

      final result = await ofTheChange();

      expect(
        _inMarkOf(result),
        containsPair('secret_in_shipped_file $_env:2', true),
      );
    });
  });

  group('the check of the shipped files on a change', () {
    test('reads only the shipped files the change touched: a secret that '
        'stood in another is not listed, and the baseline keeps its '
        'entry', () async {
      final root = await _app();
      await _program(root, ['baseline', 'update', '--add']);
      final repository = ThrowawayRepository.at(root)..commit();
      await _program(root, ['mark', '--out', _mark, '--cross-file']);
      repository.write(_manifest, _androidManifest(more: _clearText));

      final result = await _passingGate(root, [
        '--scope',
        'changed',
        '--since',
        _mark,
      ]);

      expect(_ofProjectFiles(result), [
        'advisory project_file debuggable_app $_manifest:3:7',
        'advisory project_file cleartext_traffic_allowed $_manifest:4:7',
        'advisory project_file cleartext_traffic_allowed $_infoPlist:6:5',
      ]);
      expect(_entriesOf(root), [
        'cleartext_traffic_allowed',
        'debuggable_app',
        'secret_in_shipped_file',
      ]);
    });
  });

  group('the project-file checks on a change since a commit, of which no '
      'result stood,', () {
    test('take a result in a file the change did not touch as standing, '
        'and one in a file it touched as made', () async {
      final repository = ThrowawayRepository.at(await _app());
      final base = repository.commit();
      repository.write(
        _env,
        '${_secretLine('API_SECRET')}${_secretLine('API_TOKEN')}',
      );

      final result = await _passingGate(repository.root, [
        '--scope',
        'changed',
        '--base',
        base,
      ]);

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:3': true,
        'secret_in_shipped_file $_env:1': false,
        'secret_in_shipped_file $_env:2': false,
        'cleartext_traffic_allowed $_infoPlist:6': true,
      });
    });

    test('take the result of a whole file as made only where the change '
        'created the file: a key store it wrote over stood', () async {
      final repository = ThrowawayRepository.at(await _app());
      File(
        p.join(repository.root, 'assets', 'config', 'release.jks'),
      ).writeAsBytesSync(const [0xFE, 0xED, 0xFE, 0xED, 0, 0, 0, 2]);
      final base = repository.commit();
      File(
        p.join(repository.root, 'assets', 'config', 'release.jks'),
      ).writeAsBytesSync(const [0xFE, 0xED, 0xFE, 0xED, 0, 0, 0, 3]);
      File(
        p.join(repository.root, 'assets', 'config', 'upload.keystore'),
      ).writeAsBytesSync(const [0xFE, 0xED, 0xFE, 0xED, 0, 0, 0, 2]);

      final result = await _passingGate(repository.root, [
        '--scope',
        'changed',
        '--base',
        base,
      ]);

      expect(
        _inMarkOf(result),
        allOf(
          containsPair(
            'secret_in_shipped_file assets/config/release.jks:1',
            true,
          ),
          containsPair(
            'secret_in_shipped_file assets/config/upload.keystore:1',
            false,
          ),
        ),
      );
    });
  });

  group('the project-file checks on a change in no repository', () {
    test('give a change of the manifest alone the result it made, since a '
        'mark that holds the whole-project results', () async {
      final root = await _app();
      await startChange(root, crossFile: true);
      File(
        p.join(root, _manifest),
      ).writeAsStringSync(_androidManifest(more: _clearText));
      touched(root, _manifest);

      final result = await _passingGate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
      ]);

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:3': true,
        'cleartext_traffic_allowed $_manifest:4': false,
        'cleartext_traffic_allowed $_infoPlist:6': true,
      });
    });

    test('give a change of the manifest and a Dart file the results, since '
        'a mark taken without them, the one of the platform file it did not '
        'touch as standing', () async {
      final root = await _project();
      await startChange(root);
      final manifest = File(p.join(root, _manifest));
      manifest.writeAsStringSync(
        manifest.readAsStringSync().replaceFirst(
          'android:exported="true"',
          'android:exported="true" android:enabled="true"',
        ),
      );
      File(
        p.join(root, 'lib', 'main.dart'),
      ).writeAsStringSync("void main() => print('changed');\n");
      touched(root, _manifest);
      touched(root, 'lib/main.dart');

      final run = await runGate(root, [
        '--scope',
        'changed',
        '--reporter',
        'json',
        ...changeOptions(root),
      ]);

      expect(run.exitCode, 0, reason: run.err);
      expect(_ofProjectFiles(run.result), [
        for (final result in _ofEveryCheck)
          if (!result.contains(_env)) result,
      ]);
      expect(
        _inMarkOf(run.result),
        allOf(
          containsPair('debuggable_app $_manifest:2', false),
          containsPair('cleartext_traffic_allowed $_infoPlist:6', true),
        ),
      );
    });
  });
}
