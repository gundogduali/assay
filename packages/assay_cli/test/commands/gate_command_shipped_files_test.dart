/// The check of the shipped files in the gate on a change since a mark
/// that holds the whole-project results, in a throwaway repository: a
/// change of the pubspec, which says what ships, and a change of a shipped
/// file that git ignores, which git names as no changed file. assay's own
/// engine runs for real and the standard analysis command is recorded.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _manifest = 'android/app/src/main/AndroidManifest.xml';

const _mark = '.dart_tool/assay/mark.json';

const _shipped = 'assets/config/.env';

/// A line of `.env` that binds a secret to a credential name: one of no
/// provider's format, made when the test runs.
String _secretLine(String name) => '$name=${'q8Zr2vLx' * 2}\n';

/// The pubspec of an application that ships the files of [directories].
String _pubspec(List<String> directories) => [
  'name: temporary_project',
  'publish_to: none',
  'flutter:',
  '  assets:',
  for (final directory in directories) '    - $directory',
  '',
].join('\n');

/// An application, which ignores what the Dart tools keep and the lines
/// of [ignored], whose manifest can be debugged, which ships the files of
/// `assets/config/`, one of them a `.env` with a secret, and holds a
/// `.env` with a secret in `assets/keys/`, which it does not declare.
Future<String> _app({String ignored = ''}) => temporaryProject({
  '.gitignore': '.dart_tool/\n$ignored',
  'pubspec.yaml': _pubspec(['assets/config/']),
  'analysis_options.yaml': adoptsCore,
  'lib/main.dart': "void main() => print('shop');\n",
  _shipped: _secretLine('API_SECRET'),
  'assets/keys/.env': _secretLine('SIGNING_SECRET'),
  _manifest:
      '<manifest xmlns:android="http://schemas.android.com/apk/res/android">\n'
      '  <application android:debuggable="true"/>\n'
      '</manifest>\n',
});

/// Whether each whole-project result of [result], a result of the gate on
/// a change, stood in the mark, by its rule and place, as
/// `secret_in_shipped_file assets/config/.env:1`.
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

  /// Commits the application of [_app] with the lines of [ignored] in its
  /// ignore file, and a key store in `assets/keys/`, and takes the mark of
  /// its whole-project results.
  Future<void> marked({String ignored = ''}) async {
    final root = await _app(ignored: ignored);
    File(
      p.join(root, 'assets', 'keys', 'upload.jks'),
    ).writeAsBytesSync(const [0xFE, 0xED, 0xFE, 0xED, 0, 0, 0, 2]);
    repository = ThrowawayRepository.at(root)..commit();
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

  group('the check of the shipped files on a change of the pubspec', () {
    test('reads every shipped file and takes a secret of a file that the '
        'change made ship, which it did not touch, as made, a key store as '
        'well, and one the mark holds as standing', () async {
      await marked();
      repository.write(
        'pubspec.yaml',
        _pubspec(['assets/config/', 'assets/keys/']),
      );

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:2': true,
        'secret_in_shipped_file $_shipped:1': true,
        'secret_in_shipped_file assets/keys/.env:1': false,
        'secret_in_shipped_file assets/keys/upload.jks:1': false,
      });
    });
  });

  group('the check of the shipped files on a change of a shipped file that '
      'git ignores', () {
    test('takes the file for a changed one where what it holds differs from '
        'the mark, and a secret the change wrote into it as made', () async {
      await marked(ignored: '$_shipped\n');
      File(p.join(repository.root, _shipped)).writeAsStringSync(
        '${_secretLine('API_SECRET')}${_secretLine('API_TOKEN')}',
      );

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:2': true,
        'secret_in_shipped_file $_shipped:1': true,
        'secret_in_shipped_file $_shipped:2': false,
      });
    });

    test('takes one created since the mark for a changed one, and one that '
        'holds what it held for none', () async {
      await marked(ignored: '.env*\n');
      repository.write(
        'assets/config/.env.production',
        _secretLine('API_TOKEN'),
      );

      final result = await ofTheChange();

      expect(_inMarkOf(result), {
        'debuggable_app $_manifest:2': true,
        'secret_in_shipped_file assets/config/.env.production:1': false,
      });
    });
  });
}
