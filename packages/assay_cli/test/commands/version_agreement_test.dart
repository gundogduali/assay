import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/fixtures.dart';
import '../support/temporary_project.dart';

/// The globally activated program carries rules of its own version, and a
/// project resolves the `assay_lints` package its preset comes from, which
/// names the analyzer plugin of the same version. These tests are of what
/// the program says when the two differ.
void main() {
  const older = '0.0.1';
  const warning =
      'warning: this program is assay_cli $assayVersion and the project '
      'resolves assay_lints $older, so the editor and the command line can '
      'disagree. Run `dart pub global activate assay_cli $older` to bring '
      'them into line.\n';

  group('in a project that resolves an assay_lints of another version than '
      "the program's,", () {
    late String project;

    setUp(() async {
      project = await _projectResolvingPresets(version: older);
    });

    test('check warns in one line on standard error, naming both versions '
        'and the command that brings them into line', () async {
      final run = await _run(['check'], project);

      expect(run.err, warning);
    });

    test('check judges all the same, and the warning does not change its '
        'exit code', () async {
      final passing = await _run(['check'], project);
      final failing = await _run([
        'check',
      ], await _projectResolvingPresets(version: older, source: _violating));

      expect(passing.exitCode, 0);
      expect(passing.out, contains('\nok PASS  0 blocking * '));
      expect(failing.exitCode, 1);
      expect(failing.out, contains('avoid_non_null_assertion'));
      expect(failing.err, warning);
    });

    test('check keeps the warning out of the result it writes to standard '
        'output', () async {
      final run = await _run(['check', '--reporter', 'json'], project);

      expect(jsonDecode(run.out), containsPair('verdict', 'pass'));
      expect(run.out, isNot(contains('warning')));
    });

    test('config prints both versions and the same fact, warns on standard '
        'error as well, and exits with 0', () async {
      final run = await _run(['config'], project);

      expect(run.exitCode, 0);
      expect(
        run.out,
        contains(
          '\n'
          '  Versions  assay_cli $assayVersion != assay_lints $older  !\n'
          '            They differ, so the editor and the command line can '
          'disagree. Run\n'
          '            `dart pub global activate assay_cli $older` to bring '
          'them into line.\n'
          '\n',
        ),
      );
      expect(run.err, warning);
      expect(
        (await _run(['config', '--color=always'], project)).out,
        contains(
          'assay_cli $assayVersion ≠ assay_lints $older  '
          '\x1B[33m!\x1B[0m\n',
        ),
      );
    });
  });

  group('in a project that resolves assay_lints by path, in the '
      "program's own version,", () {
    test('check does not warn', () async {
      final run = await _run(['check'], fixtureProject('clean_project'));

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
    });

    test('config prints both versions and no more', () async {
      final run = await _run(['config'], fixtureProject('clean_project'));

      expect(run.exitCode, 0);
      expect(
        run.out,
        contains(
          '\n'
          '  Versions  assay_cli $assayVersion = assay_lints $assayVersion  '
          'ok\n'
          '\n',
        ),
      );
      expect(run.err, isEmpty);
    });
  });

  group('in a project that has no assay_lints package among its packages,', () {
    late String project;

    setUp(() async {
      project = await temporaryProject({
        'analysis_options.yaml': '',
        '.dart_tool/package_config.json':
            '{"configVersion": 2, "packages": []}',
      });
    });

    test('check does not warn: there is no version to differ from', () async {
      final run = await _run(['check'], project);

      expect(run.err, isEmpty);
    });

    test('config says that the project resolves no assay_lints', () async {
      final run = await _run(['config'], project);

      expect(
        run.out,
        contains(
          '\n'
          '  Versions  assay_cli $assayVersion * the project resolves no '
          'assay_lints package\n'
          '\n',
        ),
      );
      expect(run.err, isEmpty);
    });
  });

  test('the program asks for the assay package in exactly its own version, '
      'so that one version names the program and the rules it carries', () {
    final pubspec = loadYaml(
      File(p.join(packageRoot(), 'pubspec.yaml')).readAsStringSync(),
    );

    expect(
      pubspec,
      containsPair('dependencies', containsPair('assay', assayVersion)),
    );
  });

  group('the version of assay_lints a project resolves', () {
    test('is the one in the pubspec of the assay_lints package among its '
        'packages', () async {
      final project = Project(await _projectResolvingPresets(version: '4.5.6'));
      addTearDown(project.dispose);

      expect(project.resolvedAssayLintsVersion, '4.5.6');
    });

    test('is the one of the workspace for a fixture project, which resolves '
        'assay_lints by path', () async {
      final project = Project(fixtureProject('clean_project'));
      addTearDown(project.dispose);

      expect(project.resolvedAssayLintsVersion, assayVersion);
    });

    test('is not known when the pubspec of the package states none', () async {
      final project = Project(await _projectResolvingPresets(version: null));
      addTearDown(project.dispose);

      expect(project.resolvedAssayLintsVersion, isNull);
    });

    test('is not the version of an assay package among its packages: a '
        'project adopts its preset from assay_lints, and the program is '
        'compared with that package alone', () async {
      final withBoth = await _projectResolvingPresets(
        version: assayVersion,
        assayVersion: older,
      );
      final project = Project(withBoth);
      addTearDown(project.dispose);

      expect(project.resolvedAssayLintsVersion, assayVersion);
      expect((await _run(['check'], withBoth)).err, isEmpty);
    });
  });

  group('a project that resolves assay_lints and no assay package, as a '
      'project that adopts a preset does,', () {
    test('is what every fixture project of this package is: each depends '
        'on assay_lints by path and on no other package of assay, and '
        'beyond it at most on a stand-in package', () {
      final fixtures = Directory(p.join(packageRoot(), 'test', 'fixtures'))
          .listSync()
          .whereType<Directory>()
          .map((fixture) => File(p.join(fixture.path, 'pubspec.yaml')))
          .where((pubspec) => pubspec.existsSync())
          .toList();
      expect(fixtures, isNotEmpty);

      for (final fixture in fixtures) {
        final pubspec = loadYaml(fixture.readAsStringSync());

        expect(
          pubspec,
          containsPair('dev_dependencies', {
            'assay_lints': {'path': '../../../../assay_lints'},
          }),
          reason: fixture.path,
        );
        // A fixture that uses Flutter takes its stand-in package by path.
        expect(
          (pubspec as YamlMap)['dependencies'] ?? const <String, Object?>{},
          anyOf(isEmpty, {
            'flutter': {'path': '../stand_in_packages/flutter'},
          }),
          reason: fixture.path,
        );
        expect(
          pubspec,
          isNot(contains('dependency_overrides')),
          reason: fixture.path,
        );
      }
    });

    test('is judged by check with the preset it adopts, with no '
        'configuration error and no warning', () async {
      final run = await _run(
        ['check'],
        await _projectResolvingPresets(
          version: assayVersion,
          source: _violating,
        ),
      );

      expect(run.exitCode, 1);
      expect(run.out, contains('avoid_non_null_assertion'));
      expect(run.out, isNot(contains('onfiguration error')));
      expect(run.out, startsWith('assay check * core * 11 rules * 1 file\n'));
      expect(run.err, isEmpty);
    });
  });
}

const _clean = 'int twice(int value) => value * 2;\n';
const _violating = 'int lengthOf(String? text) => text!.length;\n';

/// Creates a project that adopts the core preset and has among its packages
/// an `assay_lints` package whose pubspec states [version], or no version
/// when [version] is `null`. Its one Dart file is [source].
///
/// The package holds the preset file of the workspace's own `assay_lints`,
/// so the project's configuration is in order: only the version differs.
/// The project has no `assay` package unless [assayVersion] is given: then
/// it has one whose pubspec states that version.
Future<String> _projectResolvingPresets({
  required String? version,
  String source = _clean,
  String? assayVersion,
}) {
  final preset = File(
    p.join(presetPackageRoot(), 'lib', 'core.yaml'),
  ).readAsStringSync();
  return temporaryProject({
    '.dart_tool/package_config.json': jsonEncode({
      'configVersion': 2,
      'packages': [
        {
          'name': 'assay_lints',
          'rootUri': '../resolved/assay_lints/',
          'packageUri': 'lib/',
          'languageVersion': '3.11',
        },
        if (assayVersion != null)
          {
            'name': 'assay',
            'rootUri': '../resolved/assay/',
            'packageUri': 'lib/',
            'languageVersion': '3.11',
          },
        {
          'name': 'temporary_project',
          'rootUri': '../',
          'packageUri': 'lib/',
          'languageVersion': '3.11',
        },
      ],
    }),
    'resolved/assay_lints/pubspec.yaml': [
      'name: assay_lints',
      if (version != null) 'version: $version',
      '',
    ].join('\n'),
    'resolved/assay_lints/lib/core.yaml': preset,
    if (assayVersion != null)
      'resolved/assay/pubspec.yaml': 'name: assay\nversion: $assayVersion\n',
    'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
    'lib/a.dart': source,
  });
}

typedef _Run = ({int exitCode, String out, String err});

Future<_Run> _run(List<String> arguments, String workingDirectory) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    workingDirectory: workingDirectory,
    out: out,
    err: err,
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
