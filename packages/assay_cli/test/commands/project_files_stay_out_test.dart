/// Only `project-files` runs the project-file checks for now: the gate in
/// both scopes, the baseline and `check` neither report a result of the
/// source `project_file` nor record one, on a project whose files hold
/// what the checks are made to find. The agent plugin of this release
/// reads the source of each violation strictly and refuses a result of the
/// gate that holds one of that source, so the gate writes none until the
/// plugin reads them; the release that runs the checks in the gate brings
/// the plugin that reads them, and changes this test.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/listed_change.dart';
import '../support/temporary_project.dart';

/// An application in no repository with a blocking violation of a rule of
/// assay in `lib/violating.dart`, and files that the project-file checks
/// are made to report: a secret bound to a credential name in a dot file
/// of a declared asset directory, a manifest whose release build can be
/// debugged, backs up its data and exports a service to any app, and an
/// `Info.plist` that lets the app load any page over plain HTTP. The
/// secret is made when the test runs and is of no provider's format.
Future<String> _project() => temporaryProject({
  'pubspec.yaml':
      'name: temporary_project\n'
      'publish_to: none\n'
      'flutter:\n'
      '  assets:\n'
      '    - assets/config/\n',
  'analysis_options.yaml': adoptsCore,
  'lib/violating.dart': assertion,
  'lib/main.dart':
      "import 'violating.dart';\n"
      '\n'
      'void main() => print(lengthOf(<String?>[null].first));\n',
  'assets/config/.env': 'API_SECRET=${'q8Zr2vLx' * 2}\n',
  'android/app/src/main/AndroidManifest.xml':
      '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
      '  <application android:debuggable="true" android:allowBackup="true"\n'
      '      android:usesCleartextTraffic="true">\n'
      '    <service android:name=".Sync" android:exported="true"/>\n'
      '  </application>\n'
      '</manifest>\n',
  'ios/Runner/Info.plist':
      '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<plist version="1.0">\n'
      '<dict>\n'
      '  <key>NSAppTransportSecurity</key>\n'
      '  <dict>\n'
      '    <key>NSAllowsArbitraryLoads</key>\n'
      '    <true/>\n'
      '  </dict>\n'
      '</dict>\n'
      '</plist>\n',
});

/// The sources of the violations of the JSON result [out].
List<Object?> _sourcesIn(String out) => [
  for (final violation in jsonObjects(
    jsonObject(jsonDecode(out))['violations'],
  ))
    violation['source'],
];

/// Matches a JSON result of a command that ran no project-file check.
Matcher get _ranNoProjectFileCheck => isA<Map<String, Object?>>()
    .having(
      (result) => result.containsKey('projectFileChecks'),
      'has projectFileChecks',
      isFalse,
    )
    .having(
      (result) => jsonObject(result['summary'])['projectFile'],
      'summary.projectFile',
      0,
    );

void main() {
  late String root;

  setUp(() async {
    root = await _project();
  });

  test('the project judgement of the gate carries no project-file result, '
      'in its result and its full report', () async {
    final run = await runGate(root, ['--reporter', 'json']);

    expect(run.exitCode, 1);
    expect(_sourcesIn(run.out), everyElement('assay'));
    expect(run.result, _ranNoProjectFileCheck);
    expect(
      fullReportOf(root, '.dart_tool/assay/reports/gate-project.txt'),
      allOf(
        isNot(contains('project_file')),
        isNot(contains('AndroidManifest')),
      ),
    );
  });

  test('the gate on a change carries no project-file result, in a change '
      'that edited the manifest and a Dart file', () async {
    await startChange(root);
    final manifest = File(
      p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'),
    );
    manifest.writeAsStringSync(
      manifest.readAsStringSync().replaceFirst(
        'android:exported="true"',
        'android:exported="true" android:enabled="true"',
      ),
    );
    File(
      p.join(root, 'lib', 'main.dart'),
    ).writeAsStringSync("void main() => print('changed');\n");
    touched(root, 'android/app/src/main/AndroidManifest.xml');
    touched(root, 'lib/main.dart');

    final run = await runGate(root, [
      '--scope',
      'changed',
      '--reporter',
      'json',
      ...changeOptions(root),
    ]);

    expect(run.exitCode, 0);
    expect(run.result?['scope'], 'changed');
    expect(_sourcesIn(run.out), isNot(contains('project_file')));
    expect(run.result, _ranNoProjectFileCheck);
  });

  test('baseline update --add records no project-file result, and check '
      'reports none', () async {
    final added = await runProgram(root, ['baseline', 'update', '--add']);
    final check = await runProgram(root, [
      'check',
      '--no-baseline',
      '--reporter',
      'json',
    ]);

    expect(added.exitCode, 0);
    expect(
      Baseline.parse(
        File(p.join(root, Baseline.fileName)).readAsStringSync(),
      ).entries.map((entry) => entry.rule),
      ['avoid_non_null_assertion'],
    );
    expect(check.exitCode, 1);
    expect(_sourcesIn(check.out), ['assay']);
    expect(jsonObject(jsonDecode(check.out)), _ranNoProjectFileCheck);
  });
}
