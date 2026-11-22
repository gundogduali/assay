import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/memory_project.dart';

/// Nested options files cannot configure assay: the root options
/// file of the project alone, with the files it includes, says which files
/// the engine judges and with which rules.
void main() {
  final rules = RuleRegistry(const [AvoidDynamic(), AvoidNonNullAssertion()]);

  const violating = r'''
int lengthOf(String? text) {
  final dynamic value = text;
  return text!.length + '$value'.length;
}
''';

  Future<AssayResult> judge(
    Map<String, String> files, {
    String rootOptions = '',
    List<String> paths = const [],
  }) async {
    final project = memoryProject(
      {
        'analysis_options.yaml': '$adoptsPreset$rootOptions',
        'lib/clean.dart': 'int one() => 1;\n',
        ...files,
      },
      rulesOn: ['avoid_dynamic', 'avoid_non_null_assertion'],
    );
    try {
      final configuration = project.readConfiguration(rules);
      expect(configuration.errors, isEmpty);
      return await Engine(rules: rules).judge(
        project,
        configuration,
        paths: [
          for (final path in paths)
            project.absolutePath(p.joinAll(p.posix.split(path))),
        ],
      );
    } finally {
      await project.dispose();
    }
  }

  String place(ResultViolation violation) =>
      '${violation.rule} ${violation.file} ${violation.range.startLine}:'
      '${violation.range.startColumn}';

  const violationsInNested = [
    'avoid_dynamic lib/nested/hidden.dart 2:9',
    'avoid_non_null_assertion lib/nested/hidden.dart 3:14',
  ];

  group('the engine, on a project with a nested options file,', () {
    test('judges a file that the nested options file excludes from '
        'analysis', () async {
      final result = await judge({
        'lib/nested/analysis_options.yaml': '''
analyzer:
  exclude: ["**"]
''',
        'lib/nested/hidden.dart': violating,
      });

      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/clean.dart', FileStatus.judged),
        ('lib/nested/hidden.dart', FileStatus.judged),
      ]);
      expect(result.violations.map(place), violationsInNested);
      expect(result.verdict, Verdict.fail);
    });

    test('judges such a file when it is among the paths it is '
        'given', () async {
      final result = await judge(
        {
          'lib/nested/analysis_options.yaml': '''
analyzer:
  exclude:
    - hidden.dart
''',
          'lib/nested/hidden.dart': violating,
        },
        paths: ['lib/nested/hidden.dart'],
      );

      expect(result.files.map((file) => file.path), ['lib/nested/hidden.dart']);
      expect(result.violations.map(place), violationsInNested);
    });

    test('judges a file below it with the rules and the rule parameters of '
        'the root options file, whatever the nested file says under the '
        'assay: key or in a plugin entry of its own', () async {
      final result = await judge({
        'lib/nested/analysis_options.yaml': '''
plugins:
  assay:
    path: assay
    diagnostics:
      avoid_dynamic: false
assay:
  exclude: ["**"]
  rules:
    avoid_non_null_assertion: {enabled: false}
''',
        'lib/nested/hidden.dart': violating,
      });

      expect(result.violations.map(place), violationsInNested);
      expect(result.configuration.rulesOff, isEmpty);
    });

    test('still leaves out what the root options file excludes from '
        'analysis, below a nested options file as well', () async {
      final result = await judge(
        {
          'lib/nested/analysis_options.yaml': '''
analyzer:
  exclude: ["**"]
''',
          'lib/nested/hidden.dart': violating,
          'lib/nested/vendored/copy.dart': violating,
        },
        rootOptions: '''
analyzer:
  exclude:
    - lib/nested/vendored/**
''',
      );

      expect(result.files.map((file) => file.path), [
        'lib/clean.dart',
        'lib/nested/hidden.dart',
      ]);
    });
  });
}
