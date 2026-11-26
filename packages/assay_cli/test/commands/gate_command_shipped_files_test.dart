/// The check of the shipped files in the gate on a change since a mark
/// that holds the whole-project results, in a throwaway repository: a
/// change of the pubspec, which says what ships, and a change of a shipped
/// file that git ignores, which git names as no changed file; how git is
/// asked of those; and the entries of the baseline where the pubspec
/// cannot say what ships. assay's own engine runs for real and the
/// standard analysis command is recorded.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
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
/// `.env` with a secret in `assets/keys/`, which it does not declare, with
/// [options] after the preset it adopts and [more] files.
Future<String> _app({
  String ignored = '',
  String options = '',
  Map<String, String> more = const {},
}) => temporaryProject({
  '.gitignore': '.dart_tool/\n$ignored',
  'pubspec.yaml': _pubspec(['assets/config/']),
  'analysis_options.yaml': '$adoptsCore$options',
  ...more,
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

/// The calls of git logged in [log] that asked which shipped files git
/// ignores: each that lists the ignored files and is no question of the
/// Dart files.
List<String> _shippedLookupsIn(String log) => [
  for (final line in File(log).readAsLinesSync())
    if (line.contains('--ignored') && !line.contains('*.dart')) line,
];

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

  group('the lookup of the shipped files that git ignores', () {
    /// An application in a repository that declares `assets/icons/` with
    /// 250 icons and `assets/keys/`, which git ignores whole, under
    /// [options].
    Future<void> committed({String options = ''}) async {
      final root = await _app(
        ignored: 'assets/config/.env\nassets/keys/\n',
        options: options,
        more: {
          for (var icon = 0; icon < 250; icon++)
            'assets/icons/icon_$icon.svg': '<svg id="$icon"/>\n',
          'assets/keys/.env': _secretLine('SIGNING_SECRET'),
        },
      );
      writeFile(
        root,
        'pubspec.yaml',
        _pubspec(['assets/config/', 'assets/icons/', 'assets/keys/']),
      );
      repository = ThrowawayRepository.at(root)..commit();
    }

    Future<String> logged(List<String> arguments, {bool gate = false}) async {
      final log = p.join(temporaryDirectory(), 'git.log');
      final setup = RunSetup(git: loggedGit(log));
      final (:exitCode, :err) = gate
          ? await runGate(
              repository.root,
              arguments,
              setup: setup,
            ).then((run) => (exitCode: run.exitCode, err: run.err))
          : await runProgram(
              repository.root,
              arguments,
              setup: setup,
            ).then((run) => (exitCode: run.exitCode, err: run.err));
      expect(exitCode, 0, reason: err);
      return log;
    }

    test('asks git once at the mark and once at the gate, however many files '
        'the declared directories hold, and keeps each that git ignores, '
        'in a directory it ignores whole as well', () async {
      await committed();

      final atMark = await logged(['mark', '--out', _mark]);
      repository.write('README.md', 'The shop.\n');
      final atGate = await logged([
        '--scope',
        'changed',
        '--since',
        _mark,
      ], gate: true);

      expect(_shippedLookupsIn(atMark), hasLength(1));
      expect(_shippedLookupsIn(atGate), hasLength(1));
      expect(
        MarkFile(
          p.join(repository.root, _mark),
        ).read().mark.ignoredShipped?.digests.keys,
        [_shipped, 'assets/keys/.env'],
      );
    });

    test('asks git nothing of them where secret_in_shipped_file is '
        'off', () async {
      await committed(
        options:
            'assay:\n'
            '  project_files:\n'
            '    secret_in_shipped_file: false\n',
      );

      final atMark = await logged(['mark', '--out', _mark]);
      final atGate = await logged([
        '--scope',
        'changed',
        '--since',
        _mark,
      ], gate: true);

      expect(_shippedLookupsIn(atMark), isEmpty);
      expect(_shippedLookupsIn(atGate), isEmpty);
      expect(
        MarkFile(p.join(repository.root, _mark)).read().mark.ignoredShipped,
        isNull,
      );
    });
  });

  group('the check of the shipped files where the pubspec is not valid '
      'YAML', () {
    test('judges no file, says why, and the gate and baseline update keep '
        'the entries of its results', () async {
      final root = await _app();
      final added = await runProgram(root, ['baseline', 'update', '--add']);
      writeFile(
        root,
        'pubspec.yaml',
        'name: temporary_project\nflutter:\n  assets: [assets/config/\n',
      );

      final gate = await runGate(root, ['--reporter', 'json']);
      final updated = await runProgram(root, ['baseline', 'update']);

      expect(added.exitCode, 0, reason: added.err);
      expect(gate.exitCode, 0, reason: gate.err);
      expect(jsonObject(gate.result?['baseline'])['size'], 2);
      expect(
        gate.result?['notes'],
        contains(
          'Project-file checks: `pubspec.yaml` is not valid YAML, so it is '
          'not known which files the app ships: no check judged them, and '
          'the baseline keeps the entries of secret_in_shipped_file.',
        ),
      );
      expect(updated.exitCode, 0, reason: updated.err);
      expect(
        [
          for (final entry in Baseline.parse(
            File(p.join(root, Baseline.fileName)).readAsStringSync(),
          ).entries)
            entry.rule,
        ]..sort(),
        ['debuggable_app', 'secret_in_shipped_file'],
      );
    });
  });
}
