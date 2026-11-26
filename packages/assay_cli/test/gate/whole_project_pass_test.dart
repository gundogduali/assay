/// The whole-project run of the gate and of the baseline commands: the
/// cross-file checks where a command asks for them, and the project-file
/// checks where it asks for them, each kind apart in what the run says of
/// its passes and both together in what it found.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:test/test.dart';

import '../support/platform_projects.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// The names of the project-file checks.
final Set<String> _projectFileChecks = {
  for (final check in ProjectFileCheck.values) check.key,
};

/// The names of the cross-file checks.
final Set<String> _crossFileChecks = {
  for (final check in CrossFileCheck.values) check.key,
};

/// An application with a file that nothing imports, which `unused_files`
/// reports, and the manifest [androidManifest], one whose release build can
/// be debugged unless given, under the options [options].
Future<Project> _project({
  String androidManifest = '',
  String options = '',
}) async {
  final root = await temporaryProject({
    'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
    'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n$options',
    'bin/main.dart':
        "import 'package:temporary_project/used.dart';\n\n"
        'void main() => used();\n',
    'lib/used.dart': 'void used() {}\n',
    'lib/unused.dart': 'void unused() {}\n',
    mainManifest: androidManifest.isEmpty
        ? manifest(attributes: ' android:debuggable="true"')
        : androidManifest,
  });
  final project = Project(root);
  addTearDown(project.dispose);
  return project;
}

/// The run of the whole-project checks that a command of the gate asks for
/// with [crossFile] and [projectFiles] in [project], which must ask for
/// one.
Future<WholeProjectRun> _run(
  Project project, {
  bool crossFile = false,
  bool projectFiles = false,
}) {
  final configuration = project.readConfiguration(ruleRegistry);
  final pass =
      WholeProjectPass.askedBy(
        JudgingCommand(
          'gate',
          crossFile: crossFile,
          projectFiles: projectFiles,
        ),
        configuration,
      ) ??
      fail('No whole-project check runs.');
  return pass.run(Engine(rules: ruleRegistry), project, configuration);
}

/// Each result of [results] as `<source> <rule> <file>`.
List<String> _found(WholeProjectResults results) => [
  for (final violation in results.violations)
    '${violation.source.key} ${violation.rule} ${violation.file}',
];

void main() {
  group('the whole-project run', () {
    test('runs the project-file checks alone where a command asks for them '
        'alone, and the cross-file pass is not run', () async {
      final run = await _run(await _project(), projectFiles: true);

      expect(WholeProjectRun.statusOf(run), CrossFilePassStatus.notRun);
      expect(run.crossFile, isNull);
      expect(run.checksThatRan, _projectFileChecks);
      expect(_found(run.resultsOfTheProject), [
        'project_file debuggable_app $mainManifest',
      ]);
      expect(run.notes, isEmpty);
    });

    test('runs both kinds where a command asks for both: the cross-file pass '
        'ran, the checks of both ran, and the results of both are what it '
        'found, beside a change as in the project', () async {
      final run = await _run(
        await _project(),
        crossFile: true,
        projectFiles: true,
      );

      expect(WholeProjectRun.statusOf(run), CrossFilePassStatus.ran);
      expect(run.checksThatRan, {..._crossFileChecks, ..._projectFileChecks});
      const found = [
        'cross_file unused_files lib/unused.dart',
        'project_file debuggable_app $mainManifest',
      ];
      expect(_found(run.resultsOfTheProject), found);
      expect(_found(run.resultsBeside({'lib/used.dart'})), found);
      expect(run.violations.map((violation) => violation.fingerprint), [
        for (final violation in run.resultsOfTheProject.violations)
          violation.fingerprint,
      ]);
    });

    test('runs the cross-file checks alone where a command asks for them '
        'alone', () async {
      final run = await _run(await _project(), crossFile: true);

      expect(run.projectFiles, isNull);
      expect(run.checksThatRan, _crossFileChecks);
      expect(_found(run.resultsOfTheProject), [
        'cross_file unused_files lib/unused.dart',
      ]);
    });

    test('is not asked for where every check of the kinds a command asks for '
        'is switched off, and runs the kind that is on of two', () async {
      final project = await _project(
        options: [
          'assay:',
          '  project_files:',
          for (final check in _projectFileChecks) '    $check: false',
          '',
        ].join('\n'),
      );
      final configuration = project.readConfiguration(ruleRegistry);

      expect(
        WholeProjectPass.askedBy(
          const JudgingCommand('gate', projectFiles: true),
          configuration,
        ),
        isNull,
      );
      final run = await _run(project, crossFile: true, projectFiles: true);
      expect(run.projectFiles, isNull);
      expect(run.checksThatRan, _crossFileChecks);
    });

    test('names a platform file that the project-file checks could not judge '
        'among the files not checked, and says why in a note of their '
        'kind', () async {
      final run = await _run(
        await _project(androidManifest: '<manifest>\n  <application>\n'),
        projectFiles: true,
      );

      expect(run.notChecked, {mainManifest});
      expect(run.notes, [
        startsWith(
          'Project-file checks: `$mainManifest` is not well-formed XML, so '
          'no check judged it: ',
        ),
      ]);
      expect(run.resultsOfTheProject.violations, isEmpty);
    });

    test('on a change reads only the shipped files it touched in the check '
        'of the shipped files, and names the others among the files not '
        'checked, with no note, while the checks of the platform files read '
        'theirs', () async {
      final project = await _project();
      writeFile(
        project.root,
        'pubspec.yaml',
        [
          'name: temporary_project',
          'publish_to: none',
          'flutter:',
          '  assets:',
          '    - assets/',
          '',
        ].join('\n'),
      );
      writeFile(project.root, 'assets/.env', 'API_SECRET=${'q8Zr2vLx' * 2}\n');
      final configuration = project.readConfiguration(ruleRegistry);
      const pass = WholeProjectPass(projectFiles: true);
      final engine = Engine(rules: ruleRegistry);

      final onTheChange = await pass.run(
        engine,
        project,
        configuration,
        touched: (path) => path == 'lib/used.dart',
      );
      final onTheProject = await pass.run(engine, project, configuration);

      expect(_found(onTheChange.resultsOfTheProject), [
        'project_file debuggable_app $mainManifest',
      ]);
      expect(onTheChange.notChecked, {'assets/.env', 'pubspec.yaml'});
      expect(onTheChange.notes, isEmpty);
      expect(_found(onTheProject.resultsOfTheProject), [
        'project_file debuggable_app $mainManifest',
        'project_file secret_in_shipped_file assets/.env',
      ]);
      expect(onTheProject.notChecked, isEmpty);
    });

    test('knows the checks of both kinds by their names, as the entries of '
        'a baseline name them', () {
      expect(WholeProjectPass.checkNames, {
        ..._crossFileChecks,
        ..._projectFileChecks,
      });
    });

    test('takes the results of both kinds for the ones that stand in the '
        'mark of a project', () async {
      final project = await _project();

      final standing = await WholeProjectPass.standingIn(project, ruleRegistry);

      final run = await _run(project, crossFile: true, projectFiles: true);
      expect(
        standing,
        CrossFileMark.ofResults([
          for (final violation in run.violations) violation.fingerprint,
        ]),
      );
      expect(standing.fingerprints, hasLength(2));
    });
  });
}
