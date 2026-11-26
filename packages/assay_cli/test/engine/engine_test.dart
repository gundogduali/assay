import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/memory_project.dart';
import '../support/test_rules.dart';

void main() {
  group('the engine, on a fixture project with violations,', () {
    late AssayResult result;

    setUpAll(() async {
      result = await _judge('violating_project');
    });

    test('finds a violation of a rule that the configuration switches '
        'on', () {
      final violation = result.violations.firstWhere(
        (violation) => violation.file == 'lib/violating.dart',
      );

      expect(violation.rule, 'avoid_non_null_assertion');
      expect(violation.tier, Tier.blocking);
      expect(
        violation.range,
        const ViolationRange(
          startLine: 2,
          startColumn: 14,
          endLine: 2,
          endColumn: 15,
        ),
      );
      expect(
        violation.message,
        "The '!' operator throws at run time when the value is null.",
      );
      expect(violation.howToFix, startsWith('Handle the null case'));
    });

    test('reports no violation that a suppression hides, and none in an '
        'excluded path', () {
      // The fixture adopts the core preset. Beside the three uses of the
      // '!' operator that no suppression hides, its two suppressions without
      // a justification are violations: the one that ends line 8 and the one
      // on line 18.
      expect(result.violations.map(_place), [
        'lib/suppressed.dart 8:24',
        'lib/suppressed.dart 14:14',
        'lib/suppressed.dart 18:3',
        'lib/suppressed.dart 20:14',
        'lib/violating.dart 2:14',
      ]);
      expect(result.violations.map((violation) => violation.rule), [
        'suppression_requires_justification',
        'avoid_non_null_assertion',
        'suppression_requires_justification',
        'avoid_non_null_assertion',
        'avoid_non_null_assertion',
      ]);
    });

    test('is not silenced by the name of the rule with the prefix of another '
        'plugin', () {
      expect(
        result.violations.map(_place),
        contains('lib/suppressed.dart 14:14'),
      );
    });

    test('keeps each violation that a suppression hides, for one location '
        'and for a file', () {
      expect(result.hiddenViolations.map(_place), [
        'lib/suppressed.dart 4:14',
        'lib/suppressed.dart 8:14',
        'lib/suppressed_for_file.dart 4:41',
        'lib/suppressed_for_file.dart 6:42',
      ]);
      expect(
        result.hiddenViolations.map((violation) => violation.rule).toSet(),
        {'avoid_non_null_assertion'},
      );
    });

    test('records every suppression of a judged file with its location, '
        'its scope, its codes and whether it is justified', () {
      expect(
        result.suppressions.map(
          (recorded) => (
            recorded.file,
            recorded.suppression.line,
            recorded.suppression.scope,
            recorded.suppression.codes.single,
            recorded.suppression.isJustified,
          ),
        ),
        [
          (
            'lib/suppressed.dart',
            3,
            SuppressionScope.line,
            'assay/avoid_non_null_assertion',
            true,
          ),
          (
            'lib/suppressed.dart',
            8,
            SuppressionScope.line,
            'assay/avoid_non_null_assertion',
            false,
          ),
          (
            'lib/suppressed.dart',
            13,
            SuppressionScope.line,
            'other_plugin/avoid_non_null_assertion',
            true,
          ),
          (
            'lib/suppressed.dart',
            18,
            SuppressionScope.line,
            'assay/avoid_non_null_assertion',
            false,
          ),
          (
            'lib/suppressed_for_file.dart',
            2,
            SuppressionScope.file,
            'assay/avoid_non_null_assertion',
            true,
          ),
        ],
      );
    });

    test('lists the files it judged, and none in a path that '
        '`assay.exclude` or `analyzer.exclude` covers', () {
      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/clean.dart', FileStatus.judged),
        ('lib/interop/ffi.dart', FileStatus.judged),
        ('lib/suppressed.dart', FileStatus.judged),
        ('lib/suppressed_for_file.dart', FileStatus.judged),
        ('lib/violating.dart', FileStatus.judged),
      ]);
    });

    test("is silent for a rule in a path of the rule's own `exclude`", () {
      expect(
        [
          ...result.violations,
          ...result.hiddenViolations,
        ].map((violation) => violation.file),
        isNot(contains('lib/interop/ffi.dart')),
      );
    });

    test('fails the project on a blocking violation, with its counts', () {
      expect(result.verdict, Verdict.fail);
      expect(result.failedBecause, [FailureReason.blockingViolation]);
      expect(result.blocking, 5);
      expect(result.advisory, 0);
      expect(result.filesJudged, 5);
      expect(result.filesNotJudged, 0);
      expect(result.compileErrors, isEmpty);
    });

    test('names the command, the scope and the configuration', () {
      expect(result.command, 'check');
      expect(result.scope, ResultScope.project);
      expect(result.configuration.optionsFile, 'analysis_options.yaml');
      expect(result.configuration.preset, 'core');
      expect(result.configuration.presetIsDevelopmentVariant, isTrue);
      expect(result.configuration.rulesOn, [
        'avoid_dynamic',
        'avoid_non_null_assertion',
        'avoid_swallowed_errors',
        'no_placeholder_implementation',
        'suppression_requires_justification',
        'no_equal_branches',
        'test_requires_assertion',
        'no_trivial_assertion',
        'setstate_after_await',
        'dispose_owned_resources',
        'no_side_effects_in_build',
      ]);
      expect(result.configuration.rulesOff, isEmpty);
    });
  });

  group('the engine, given paths,', () {
    test('judges only the files at and below them', () async {
      final project = fixtureProject('violating_project');
      final result = await _judge(
        'violating_project',
        paths: [
          p.join(project, 'lib', 'violating.dart'),
          p.join(project, 'lib', 'interop'),
        ],
      );

      expect(result.scope, ResultScope.paths);
      expect(result.files.map((file) => file.path), [
        'lib/interop/ffi.dart',
        'lib/violating.dart',
      ]);
      expect(result.violations.map(_place), ['lib/violating.dart 2:14']);
    });

    test('still judges nothing in an excluded path', () async {
      final project = fixtureProject('violating_project');
      final result = await _judge(
        'violating_project',
        paths: [
          p.join(project, 'lib', 'legacy', 'old.dart'),
          p.join(project, 'lib', 'vendored'),
        ],
      );

      expect(result.files, isEmpty);
      expect(result.violations, isEmpty);
      expect(result.verdict, Verdict.pass);
    });
  });

  group('the engine, told that no suppression silences a rule,', () {
    late AssayResult result;

    setUpAll(() async {
      result = await _judge(
        'violating_project',
        neverSilenced: {'avoid_non_null_assertion'},
      );
    });

    test('reports every violation of that rule and hides none', () {
      expect(result.hiddenViolations, isEmpty);
      expect(
        result.violations
            .where((violation) => violation.rule == 'avoid_non_null_assertion')
            .map(_place),
        [
          'lib/suppressed.dart 4:14',
          'lib/suppressed.dart 8:14',
          'lib/suppressed.dart 14:14',
          'lib/suppressed.dart 20:14',
          'lib/suppressed_for_file.dart 4:41',
          'lib/suppressed_for_file.dart 6:42',
          'lib/violating.dart 2:14',
        ],
      );
      // The other rule of the preset that finds something in the fixture is
      // judged as before.
      expect(
        result.violations
            .where((violation) => violation.rule != 'avoid_non_null_assertion')
            .map(_place),
        ['lib/suppressed.dart 8:24', 'lib/suppressed.dart 18:3'],
      );
    });

    test('still records the suppressions that name it', () {
      expect(result.suppressions, hasLength(5));
    });
  });

  group('the engine, on a fixture project that is clean,', () {
    late AssayResult result;

    setUpAll(() async {
      result = await _judge('clean_project');
    });

    test('passes with no violation', () {
      expect(result.verdict, Verdict.pass);
      expect(result.failedBecause, isEmpty);
      expect(result.violations, isEmpty);
      expect(result.hiddenViolations, isEmpty);
    });

    test('leaves out the generated files by default', () {
      expect(result.files.map((file) => file.path), ['lib/clean.dart']);
    });
  });

  group('the engine, on a fixture project with a file that does not '
      'compile,', () {
    late AssayResult result;

    setUpAll(() async {
      result = await _judge('broken_project');
    });

    test('lists the file as not judged, beside the files it judged', () {
      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/broken.dart', FileStatus.notJudged),
        ('lib/fine.dart', FileStatus.judged),
      ]);
      expect(result.filesJudged, 1);
      expect(result.filesNotJudged, 1);
    });

    test('reports the compile errors of the file', () {
      expect(result.compileErrors, hasLength(1));
      final error = result.compileErrors.single;
      expect(error.file, 'lib/broken.dart');
      expect(error.code, 'invalid_assignment');
      expect(error.message, contains("can't be assigned"));
      expect(
        error.range,
        const ViolationRange(
          startLine: 2,
          startColumn: 22,
          endLine: 2,
          endColumn: 36,
        ),
      );
    });

    test('applies no rule to the file and records none of its '
        'suppressions', () {
      expect(result.violations, isEmpty);
      expect(result.hiddenViolations, isEmpty);
      expect(result.suppressions, isEmpty);
    });

    test('fails the project because of the compile error', () {
      expect(result.verdict, Verdict.fail);
      expect(result.failedBecause, [FailureReason.compileError]);
    });
  });

  group('the engine, with the rules and the configuration it is given,', () {
    final rules = RuleRegistry(const [
      AvoidNonNullAssertion(),
      ReportNamedFunctions(),
      ReportTrustingFunctions(),
    ]);
    const source = '''
void target() {}

void other() {}

int lengthOf(String? text) => text!.length;

void trustEveryone() {}
''';

    /// Judges the project whose preset switches on the rules named
    /// [rulesOn] and whose root options file is [options].
    Future<AssayResult> judge(
      List<String> rulesOn, {
      String options = adoptsPreset,
      RuleRegistry? engineRules,
      Map<String, String> files = const {},
    }) async {
      final project = memoryProject({
        'analysis_options.yaml': options,
        'lib/source.dart': source,
        ...files,
      }, rulesOn: rulesOn);
      try {
        final configuration = project.readConfiguration(rules);
        expect(configuration.errors, isEmpty);
        return await Engine(
          rules: engineRules ?? rules,
        ).judge(project, configuration);
      } finally {
        await project.dispose();
      }
    }

    test('runs each rule that is on, and gives each violation the tier of '
        'its rule', () async {
      final result = await judge([
        'avoid_non_null_assertion',
        'report_named_functions',
      ]);

      expect(
        result.violations.map((violation) => (violation.rule, violation.tier)),
        [
          ('report_named_functions', Tier.advisory),
          ('avoid_non_null_assertion', Tier.blocking),
        ],
      );
      expect(result.blocking, 1);
      expect(result.advisory, 1);
    });

    test('gives each violation the security class of its rule, and none to '
        'a violation of a rule that has none', () async {
      final result = await judge([
        'avoid_non_null_assertion',
        'report_named_functions',
        'report_trusting_functions',
      ]);

      expect(
        result.violations.map(
          (violation) => (violation.rule, violation.security),
        ),
        [
          ('report_named_functions', null),
          ('avoid_non_null_assertion', null),
          (
            'report_trusting_functions',
            const SecurityClass([295], MobileRisk.m5, 8.1),
          ),
        ],
      );
    });

    test('passes a project that has advisory violations only', () async {
      final result = await judge(['report_named_functions']);

      expect(result.violations.map(_place), ['lib/source.dart 1:1']);
      expect(result.verdict, Verdict.pass);
    });

    test('runs no rule that the rule map does not switch on', () async {
      final result = await judge(['avoid_non_null_assertion']);

      expect(result.violations.map((violation) => violation.rule), [
        'avoid_non_null_assertion',
      ]);
    });

    test('runs no rule that the project switched off, and names it', () async {
      final result = await judge(
        ['avoid_non_null_assertion', 'report_named_functions'],
        options:
            '''
$adoptsPreset
assay:
  rules:
    avoid_non_null_assertion: {enabled: false}
''',
      );

      expect(result.violations.map((violation) => violation.rule), [
        'report_named_functions',
      ]);
      expect(result.configuration.presetIsDevelopmentVariant, isFalse);
      expect(result.configuration.rulesOn, ['report_named_functions']);
      expect(result.configuration.rulesOff, ['avoid_non_null_assertion']);
    });

    test('runs a rule with the rule parameters of the configuration', () async {
      final result = await judge(
        ['report_named_functions'],
        options:
            '''
$adoptsPreset
assay:
  rules:
    report_named_functions: {names: [other]}
''',
      );

      expect(result.violations.map(_place), ['lib/source.dart 3:1']);
    });

    test('reads a configuration that an included file of a package '
        'sets', () async {
      final result = await judge(
        ['report_named_functions'],
        options: 'include: package:shared_options/options.yaml\n',
        files: {
          'shared_options/lib/options.yaml':
              '''
$adoptsPreset
assay:
  exclude: ["shared_options/**"]
  rules:
    report_named_functions: {names: [other]}
''',
        },
      );

      expect(result.violations.map(_place), ['lib/source.dart 3:1']);
    });

    test('refuses a configuration that switches on a rule it does not '
        'have', () async {
      await expectLater(
        judge([
          'report_named_functions',
        ], engineRules: RuleRegistry(const [AvoidNonNullAssertion()])),
        throwsStateError,
      );
    });
  });
}

String _place(ResultViolation violation) =>
    '${violation.file} ${violation.range.startLine}:'
    '${violation.range.startColumn}';

/// The result of the engine for the fixture project named [fixture], judged
/// under its own configuration with assay's rule registry.
Future<AssayResult> _judge(
  String fixture, {
  List<String> paths = const [],
  Set<String> neverSilenced = const {},
}) async {
  final project = Project(fixtureProject(fixture));
  try {
    final configuration = project.readConfiguration(ruleRegistry);
    expect(configuration.errors, isEmpty);
    return await Engine(
      rules: ruleRegistry,
      neverSilenced: neverSilenced,
    ).judge(project, configuration, paths: paths);
  } finally {
    await project.dispose();
  }
}
