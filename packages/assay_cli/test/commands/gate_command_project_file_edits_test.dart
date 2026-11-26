/// The results of the project-file checks on a change since a mark that
/// holds the whole-project results, in a throwaway repository, where the
/// session edits a project file: which results it made and which stood. A
/// result is told apart by what it is, not by the line it is on, so that
/// an edit of other text on its line hands nothing over. assay's own
/// engine runs for real and the standard analysis command is recorded.
library;

import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _manifest = 'android/app/src/main/AndroidManifest.xml';

const _service = 'assets/config/service.json';

const _mark = '.dart_tool/assay/mark.json';

const _configuration = 'android/app/src/main/res/xml/network.xml';

/// A network security configuration that lets the app send clear text to
/// any host, which the manifest of [_app] does not name.
const _anyHost =
    '<network-security-config>\n'
    '  <base-config cleartextTrafficPermitted="true"/>\n'
    '</network-security-config>\n';

/// The attributes of an application that name [_configuration].
const _naming =
    'android:allowBackup="true" '
    'android:networkSecurityConfig="@xml/network"';

/// A secret of no provider's format, made when the test runs.
final String _secret = 'q8Zr2vLx' * 2;

/// The manifest of an app whose release build can be debugged and backs
/// up its data, with [first] the first line of the attributes of its
/// application and [second] the second.
String _androidManifest({
  String first = 'android:label="shop" android:debuggable="true"',
  String second = 'android:allowBackup="true"',
}) =>
    '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '  <application $first\n'
    '      $second>\n'
    '  </application>\n'
    '</manifest>\n';

/// A JSON asset whose last key binds a secret, with [after] after it.
String _serviceJson({String after = ''}) =>
    '{\n'
    '  "endpoint": "https://api.shop.dev",\n'
    '  "apiSecret": "$_secret"$after\n'
    '}\n';

/// An application, which ignores what the Dart tools keep, with the
/// manifest of [_androidManifest] and the asset of [_serviceJson] in a
/// declared directory.
Future<String> _app() => temporaryProject({
  '.gitignore': '.dart_tool/\n',
  'pubspec.yaml':
      'name: temporary_project\n'
      'publish_to: none\n'
      'flutter:\n'
      '  assets:\n'
      '    - assets/config/\n',
  'analysis_options.yaml': adoptsCore,
  'lib/main.dart': "void main() => print('shop');\n",
  _manifest: _androidManifest(),
  _service: _serviceJson(),
  _configuration: _anyHost,
});

/// Whether each project-file result of [result], a result of the gate on a
/// change, stood in the mark, by its rule and place, as
/// `debuggable_app android/app/src/main/AndroidManifest.xml:2`.
Map<String, bool> _inMarkOf(Map<String, Object?>? result) => {
  for (final violation in jsonObjects(result?['violations']))
    if (violation case {
      'source': 'project_file',
      'rule': final String rule,
      'file': final String file,
      'range': {'startLine': final int line},
      'inMark': final bool held,
    })
      '$rule $file:$line': held,
};

void main() {
  late ThrowawayRepository repository;

  setUp(() async {
    repository = ThrowawayRepository.at(await _app())..commit();
    final run = await runProgram(repository.root, [
      'mark',
      '--out',
      _mark,
      '--cross-file',
    ]);
    expect(run.exitCode, 0, reason: run.err);
  });

  Future<void> markAgain() async {
    final run = await runProgram(repository.root, [
      'mark',
      '--out',
      _mark,
      '--cross-file',
    ]);
    expect(run.exitCode, 0, reason: run.err);
  }

  Future<Map<String, Object?>?> ofTheChange() async {
    final run = await runGate(repository.root, [
      '--scope',
      'changed',
      '--since',
      _mark,
      '--reporter',
      'json',
    ]);
    expect(run.exitCode, 0, reason: run.err);
    return run.result;
  }

  group('a result of a project-file check on a change that edited its '
      'file', () {
    test('stood where the change edited other attributes on its line, and '
        'one the change wrote beside it is made', () async {
      repository.write(
        _manifest,
        _androidManifest(
          first: 'android:label="Shop" android:debuggable="true"',
          second:
              'android:allowBackup="true" android:hardwareAccelerated="true" '
              'android:usesCleartextTraffic="true"',
        ),
      );

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:2': true,
        'app_backup_allowed $_manifest:3': true,
        'cleartext_traffic_allowed $_manifest:3': false,
      });
    });

    test('stood where the change wrote a key after it, which ends its line '
        'with a comma, and a secret the change wrote is made', () async {
      repository.write(
        _service,
        _serviceJson(after: ',\n  "retries": 3,\n  "apiToken": "${_secret}9"'),
      );

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:2': true,
        'app_backup_allowed $_manifest:3': true,
        'secret_in_shipped_file $_service:3': true,
        'secret_in_shipped_file $_service:5': false,
      });
    });
  });

  group('a result of the network security configuration on a change that '
      'touched the manifest', () {
    test('is made where the change named the configuration, which it did '
        'not touch', () async {
      repository.write(_manifest, _androidManifest(second: _naming));

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:2': true,
        'app_backup_allowed $_manifest:3': true,
        'cleartext_traffic_allowed $_configuration:2': false,
      });
    });

    test('stood where the mark holds it', () async {
      repository
        ..write(_manifest, _androidManifest(second: _naming))
        ..commit();
      await markAgain();
      repository.write(
        _manifest,
        _androidManifest(
          first: 'android:label="Shop" android:debuggable="true"',
          second: _naming,
        ),
      );

      final result = await ofTheChange();

      expect(
        _inMarkOf(result),
        containsPair('cleartext_traffic_allowed $_configuration:2', true),
      );
    });
  });
}
