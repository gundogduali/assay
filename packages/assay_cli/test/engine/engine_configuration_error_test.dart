import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/memory_project.dart';

void main() {
  group('the engine, given a configuration that is in error,', () {
    late AssayResult result;

    setUpAll(() async {
      final project = Project(fixtureProject('misconfigured_project'));
      try {
        result = await Engine(
          rules: ruleRegistry,
        ).judge(project, project.readConfiguration(ruleRegistry));
      } finally {
        await project.dispose();
      }
    });

    test('judges nothing', () {
      expect(result.files, isEmpty);
      expect(result.violations, isEmpty);
      expect(result.hiddenViolations, isEmpty);
      expect(result.compileErrors, isEmpty);
      expect(result.suppressions, isEmpty);
    });

    test('fails the project because of the configuration error', () {
      expect(result.verdict, Verdict.fail);
      expect(result.failedBecause, [FailureReason.configurationError]);
    });

    test('names each configuration error with its file, its key and what is '
        'wrong', () {
      expect(
        result.configuration.errors.map((error) => (error.file, error.key)),
        [
          ('analysis_options.yaml', 'assay.excluded'),
          ('analysis_options.yaml', 'assay.rules.avoid_non_null_assertion.max'),
        ],
      );
      expect(
        result.configuration.errors.first.message,
        'The `assay:` key has no key `excluded`. Its keys are `exclude`, '
        '`rules`, `cross_file`, `assets`, `project_files` and `gate`.',
      );
    });

    test('still names the command, the scope and the options file', () {
      expect(result.command, 'check');
      expect(result.scope, ResultScope.project);
      expect(result.configuration.optionsFile, 'analysis_options.yaml');
    });
  });

  group('the engine, given a configuration error that something else than '
      'the configuration reader found,', () {
    const unreadableBaseline = ResultConfigurationError(
      file: 'assay_baseline.json',
      key: null,
      message: 'The baseline file cannot be read: it is not JSON.',
    );

    test('judges nothing, though the configuration itself is in order, and '
        'names that error', () async {
      final rules = RuleRegistry(const [AvoidNonNullAssertion()]);
      final project = memoryProject(
        {
          'analysis_options.yaml': adoptsPreset,
          'lib/a.dart': 'int first(int? value) => value!;\n',
        },
        rulesOn: const ['avoid_non_null_assertion'],
      );
      try {
        final configuration = project.readConfiguration(rules);
        final result = await Engine(rules: rules).judge(
          project,
          configuration,
          command: const JudgingCommand(
            'check',
            otherConfigurationErrors: [unreadableBaseline],
          ),
        );

        expect(configuration.hasErrors, isFalse);
        expect(result.files, isEmpty);
        expect(result.violations, isEmpty);
        expect(result.failedBecause, [FailureReason.configurationError]);
        expect(result.configuration.errors, [unreadableBaseline]);
      } finally {
        await project.dispose();
      }
    });
  });

  group('a configuration error in a result', () {
    final rules = RuleRegistry(const [AvoidNonNullAssertion()]);

    Future<List<ResultConfigurationError>> errorsOf(
      Map<String, String> files,
    ) async {
      final project = memoryProject(files);
      try {
        final result = await Engine(
          rules: rules,
        ).judge(project, project.readConfiguration(rules));
        return result.configuration.errors;
      } finally {
        await project.dispose();
      }
    }

    test('has no key when an options file as a whole is in error', () async {
      final errors = await errorsOf({
        'analysis_options.yaml': 'include: options/shared.yaml',
        'options/shared.yaml': '- not\n- a map\n',
      });

      expect(
        errors.map((error) => (error.file, error.key)),
        contains(('options/shared.yaml', null)),
      );
    });

    test('names an options file outside the project by its address', () async {
      final errors = await errorsOf({
        'analysis_options.yaml': 'include: ../elsewhere/shared.yaml',
        '../elsewhere/shared.yaml': '- not\n- a map\n',
      });

      expect(
        errors.map((error) => error.file),
        contains(
          allOf(startsWith('file:///'), endsWith('/elsewhere/shared.yaml')),
        ),
      );
    });
  });

  test('the engine reports no configuration error for a configuration that '
      'has none', () async {
    final project = Project(fixtureProject('clean_project'));
    try {
      final result = await Engine(
        rules: ruleRegistry,
      ).judge(project, project.readConfiguration(ruleRegistry));

      expect(result.configuration.errors, isEmpty);
      expect(result.failedBecause, isEmpty);
    } finally {
      await project.dispose();
    }
  });
}
