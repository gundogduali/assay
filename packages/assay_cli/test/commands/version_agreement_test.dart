import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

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

  group('the agreement between the version of the program and the version '
      'of assay_lints a project resolves', () {
    test('has nothing to say when the two are the same', () {
      const agreement = VersionAgreement(program: '1.2.0', project: '1.2.0');

      expect(agreement.differ, isFalse);
      expect(agreement.warning, isNull);
      expect(agreement.consequence, isNull);
    });

    test('warns when the program is the newer one, names both versions, '
        "and gives the command that moves the program to the project's", () {
      const agreement = VersionAgreement(program: '1.3.0', project: '1.2.0');

      expect(agreement.differ, isTrue);
      expect(
        agreement.warning,
        'warning: this program is assay_cli 1.3.0 and the project resolves '
        'assay_lints 1.2.0, so the editor and the command line can '
        'disagree. Run `dart pub global activate assay_cli 1.2.0` to bring '
        'them into line.',
      );
    });

    test('warns in the same words when the program is the older one', () {
      const agreement = VersionAgreement(program: '1.1.0', project: '1.2.0');

      expect(agreement.differ, isTrue);
      expect(
        agreement.warning,
        'warning: this program is assay_cli 1.1.0 and the project resolves '
        'assay_lints 1.2.0, so the editor and the command line can '
        'disagree. Run `dart pub global activate assay_cli 1.2.0` to bring '
        'them into line.',
      );
    });

    test('has nothing to say when the version of the project is not '
        'known', () {
      const agreement = VersionAgreement(program: '1.2.0', project: null);

      expect(agreement.differ, isFalse);
      expect(agreement.warning, isNull);
    });

    test("is with the program's own version unless another is given", () {
      expect(const VersionAgreement(project: null).program, assayVersion);
    });
  });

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

    test('metrics warns in the same line, and still measures and exits with '
        '0', () async {
      final run = await _run(['metrics'], project);

      expect(run.exitCode, 0);
      expect(run.err, warning);
      expect(run.out, startsWith('assay metrics * '));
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

    test('gate warns in the same line when it judges the project, and its '
        'verdict and its exit code stay as they are', () async {
      final passing = await runProgram(project, ['gate']);
      final failing = await runProgram(
        await _projectResolvingPresets(version: older, source: _violating),
        ['gate', '--reporter', 'json'],
      );

      expect(passing.exitCode, 0);
      expect(passing.err, warning);
      expect(passing.out, isNot(contains('warning')));
      expect(failing.exitCode, 1);
      expect(failing.err, warning);
      expect(jsonDecode(failing.out), containsPair('verdict', 'fail'));
      expect(failing.out, isNot(contains(warning.trim())));
    });

    test('gate warns in the same line when it judges the changed files of '
        'a session by hand', () async {
      observe(project);

      final run = await runProgram(project, [
        'gate',
        '--scope',
        'changed',
        '--reporter',
        'json',
      ]);

      expect(run.exitCode, 0);
      expect(run.err, warning);
      expect(jsonDecode(run.out), containsPair('scope', 'changed'));
      expect(run.out, isNot(contains(warning.trim())));
    });

    test('gate, as the turn-end hook of an agent, warns on standard error '
        'and keeps standard output for its answer: nothing, when the '
        'gate passes with nothing new', () async {
      observe(project);

      final run = await runGate(project, [
        '--agent',
        'claude-code',
      ], input: claudeCodeTurnEndInput());

      expect(run.exitCode, 0);
      expect(run.err, warning);
      expect(run.out, isEmpty);
    });

    test('baseline status and baseline update warn in the same line, and '
        'their exit codes stay as they are', () async {
      final status = await runProgram(project, ['baseline', 'status']);
      final update = await runProgram(project, ['baseline', 'update']);

      expect(status.exitCode, 0);
      expect(status.err, warning);
      expect(status.out, isNot(contains('warning')));
      expect(update.exitCode, 0);
      expect(update.err, warning);
      expect(update.out, isNot(contains('warning')));
    });

    test('the hook after an edit and the hook at session start judge '
        'nothing and print nothing at all, the warning included', () async {
      final file = p.join(project, 'lib', 'a.dart');
      final hooks = {
        ['session', 'start']: {
          'hook_event_name': 'SessionStart',
          'source': 'startup',
        },
        ['ledger', 'record']: {
          'hook_event_name': 'PostToolUse',
          'tool_name': 'Write',
          'tool_input': {'file_path': file, 'content': _clean},
        },
      };

      for (final MapEntry(key: command, value: input) in hooks.entries) {
        final out = StringBuffer();
        final err = StringBuffer();
        final exitCode = await runAssay(
          [...command, '--agent', 'claude-code'],
          CommandEnvironment(
            workingDirectory: project,
            out: out,
            err: err,
            git: hermeticGit,
            readInput: () async => jsonEncode({'session_id': 's1', ...input}),
          ),
        );

        expect(exitCode, 0, reason: '$command');
        expect('$out', isEmpty, reason: '$command');
        expect('$err', isEmpty, reason: '$command');
      }
      expect(
        File(p.join(project, '.dart_tool', 'assay', 'ledger.log')).existsSync(),
        isFalse,
        reason: 'Neither hook failed.',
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

  group('in a project whose package configuration cannot be read,', () {
    late String project;

    setUp(() async {
      project = await temporaryProject({
        'analysis_options.yaml': '',
        '.dart_tool/package_config.json': '{"configVersion": 2, "packages": [',
      });
    });

    test('check does not warn: the version of the project is not '
        'known', () async {
      final run = await _run(['check'], project);

      expect(run.err, isNot(contains('warning')));
    });

    test('config says that the project resolves no assay_lints', () async {
      final run = await _run(['config'], project);

      expect(
        run.out,
        contains(
          '  Versions  assay_cli $assayVersion * the project resolves no '
          'assay_lints package\n',
        ),
      );
      expect(run.err, isNot(contains('warning')));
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

  test('the package declares the executable `assay`, so that activating it '
      'installs the bare command of that name', () {
    final pubspec = loadYaml(
      File(p.join(packageRoot(), 'pubspec.yaml')).readAsStringSync(),
    );

    expect(pubspec, containsPair('name', 'assay_cli'));
    expect(pubspec, containsPair('executables', {'assay': null}));
    expect(
      File(p.join(packageRoot(), 'bin', 'assay.dart')).existsSync(),
      isTrue,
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

        // A fixture that uses Flutter, or a package that stands in for
        // another, takes the stand-in package by path.
        final devDependencies = {
          ...?((pubspec as YamlMap)['dev_dependencies'] as YamlMap?)?.value,
        };
        expect(devDependencies.remove('assay_lints'), {
          'path': '../../../../assay_lints',
        }, reason: fixture.path);
        expect(devDependencies, _standIns, reason: fixture.path);
        // One fixture is a project on another version of the analyzer
        // package than the plugin of assay accepts.
        final onAnotherAnalyzer =
            p.basename(fixture.parent.path) == 'other_analyzer_project';
        expect(
          pubspec['dependencies'] ?? const <String, Object?>{},
          onAnotherAnalyzer ? {'analyzer': '^10.0.0'} : _standIns,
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
    CommandEnvironment(workingDirectory: workingDirectory, out: out, err: err),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}

/// Matches a map of dependencies on stand-in packages only, each taken by
/// path from the directory of the stand-in packages, or none.
final Matcher _standIns = predicate<Map<Object?, Object?>>(
  (dependencies) => dependencies.entries.every(
    (dependency) =>
        dependency.value is Map &&
        (dependency.value as Map?)?['path'] ==
            '../stand_in_packages/${dependency.key}',
  ),
  'dependencies on stand-in packages only',
);
