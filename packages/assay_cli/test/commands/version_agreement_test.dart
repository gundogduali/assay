import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/fixtures.dart';
import '../support/temporary_project.dart';

/// The globally activated program carries rules of its own version, and a
/// project resolves the `assay` package its preset and the analyzer plugin
/// come from. These tests are of what the program says when the two differ
///.
void main() {
  const older = '0.0.1';
  const warning =
      'warning: this program is assay_cli $assayVersion and the project '
      'resolves assay $older, so the editor and the command line can '
      'disagree. Run `dart pub global activate assay_cli $older` to bring '
      'them into line.\n';

  group('in a project that resolves an assay of another version than the '
      "program's,", () {
    late String project;

    setUp(() async {
      project = await _projectResolvingAssay(version: older);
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
      ], await _projectResolvingAssay(version: older, source: _violating));

      expect(passing.exitCode, 0);
      expect(passing.out, contains('check of the project: pass.'));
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
          '\nversions:\n'
          '  this program: assay_cli $assayVersion\n'
          '  the project resolves: assay $older\n'
          '  They differ, so the editor and the command line can disagree. '
          'Run `dart pub global activate assay_cli $older` to bring them '
          'into line.\n',
        ),
      );
      expect(run.err, warning);
    });
  });

  group("in a project that resolves assay by path, in the program's own "
      'version,', () {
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
          '\nversions:\n'
          '  this program: assay_cli $assayVersion\n'
          '  the project resolves: assay $assayVersion\n'
          '\n',
        ),
      );
      expect(run.err, isEmpty);
    });
  });

  group('in a project that has no assay package among its packages,', () {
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

    test('config says that the project resolves no assay', () async {
      final run = await _run(['config'], project);

      expect(
        run.out,
        contains(
          '\nversions:\n'
          '  this program: assay_cli $assayVersion\n'
          '  the project resolves: no assay package\n'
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

  group('the version of assay a project resolves', () {
    test('is the one in the pubspec of the assay package among its '
        'packages', () async {
      final project = Project(await _projectResolvingAssay(version: '4.5.6'));
      addTearDown(project.dispose);

      expect(project.resolvedAssayVersion, '4.5.6');
    });

    test('is the one of the workspace for a fixture project, which resolves '
        'assay by path', () async {
      final project = Project(fixtureProject('clean_project'));
      addTearDown(project.dispose);

      expect(project.resolvedAssayVersion, assayVersion);
    });

    test('is not known when the pubspec of the package states none', () async {
      final project = Project(await _projectResolvingAssay(version: null));
      addTearDown(project.dispose);

      expect(project.resolvedAssayVersion, isNull);
    });
  });
}

const _clean = 'int twice(int value) => value * 2;\n';
const _violating = 'int lengthOf(String? text) => text!.length;\n';

/// Creates a project that adopts the core preset and has among its packages
/// an `assay` package whose pubspec states [version], or no version when
/// [version] is `null`. Its one Dart file is [source].
///
/// The package holds the preset file of the workspace's own `assay`, so the
/// project's configuration is in order: only the version differs.
Future<String> _projectResolvingAssay({
  required String? version,
  String source = _clean,
}) {
  final preset = File(
    p.join(workspaceRoot(), 'packages', 'assay', 'lib', 'core.yaml'),
  ).readAsStringSync();
  return temporaryProject({
    '.dart_tool/package_config.json': jsonEncode({
      'configVersion': 2,
      'packages': [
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
    'resolved/assay/pubspec.yaml': [
      'name: assay',
      if (version != null) 'version: $version',
      '',
    ].join('\n'),
    'resolved/assay/lib/core.yaml': preset,
    'analysis_options.yaml': 'include: package:assay/core.yaml\n',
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
