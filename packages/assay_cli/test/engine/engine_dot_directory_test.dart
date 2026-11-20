import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/memory_project.dart';

/// A Dart file inside a source directory of the project is judged wherever
/// it is there: a leading dot in the name of a directory below `lib`, or in
/// its own name, hides it from the analyzer's listing of a project and not
/// from assay's engine. What stays out are the directories directly under
/// the project root whose name starts with a dot, which hold what editors
/// and tools keep beside the source, and the directories of tools and of
/// version control at any depth.
void main() {
  final rules = RuleRegistry(const [AvoidDynamic(), AvoidNonNullAssertion()]);

  const violating = '''
int hiddenLength(String? text) {
  final dynamic value = text;
  return text!.length + '\$value'.length;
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
        'lib/main.dart': '''
import '.impl/hidden.dart';

int lengthOf(String? text) => hiddenLength(text);
''',
        'lib/.impl/hidden.dart': violating,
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

  const violationsInHidden = [
    'avoid_dynamic lib/.impl/hidden.dart 2:9',
    'avoid_non_null_assertion lib/.impl/hidden.dart 3:14',
  ];

  group('the engine, on a project with a Dart file in a directory whose '
      'name starts with a dot,', () {
    test('judges the file like any other', () async {
      final result = await judge({});

      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/.impl/hidden.dart', FileStatus.judged),
        ('lib/main.dart', FileStatus.judged),
      ]);
      expect(result.violations.map(place), violationsInHidden);
      expect(result.verdict, Verdict.fail);
    });

    test('judges the file when it, or its directory, is among the paths it '
        'is given', () async {
      for (final path in ['lib/.impl/hidden.dart', 'lib/.impl']) {
        final result = await judge({}, paths: [path]);

        expect(result.files.map((file) => file.path), [
          'lib/.impl/hidden.dart',
        ], reason: 'given $path');
        expect(result.violations.map(place), violationsInHidden);
      }
    });

    test('does not judge the file when it does not compile', () async {
      final result = await judge({
        'lib/.impl/hidden.dart': "int hiddenLength(String? text) => 'x';\n",
      });

      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/.impl/hidden.dart', FileStatus.notJudged),
        ('lib/main.dart', FileStatus.judged),
      ]);
      expect(result.compileErrors.single.file, 'lib/.impl/hidden.dart');
    });

    test('judges a Dart file whose own name starts with a dot', () async {
      final result = await judge({'lib/.hidden.dart': violating});

      expect(result.files.map((file) => file.path), [
        'lib/.hidden.dart',
        'lib/.impl/hidden.dart',
        'lib/main.dart',
      ]);
      expect(
        result.violations.map(place),
        containsAll([
          'avoid_dynamic lib/.hidden.dart 2:9',
          'avoid_non_null_assertion lib/.hidden.dart 3:14',
        ]),
      );
    });

    test('still judges nothing there that the configuration excludes: by '
        '`assay.exclude`, by its default for generated files, or by '
        '`analyzer.exclude`', () async {
      final excluded = await judge(
        {},
        rootOptions: '''
assay:
  exclude: ["lib/.impl/**"]
''',
      );
      final generated = await judge({'lib/.impl/model.g.dart': violating});
      final outOfAnalysis = await judge(
        {},
        rootOptions: '''
analyzer:
  exclude:
    - lib/.impl/**
''',
      );

      expect(excluded.files.map((file) => file.path), ['lib/main.dart']);
      expect(generated.files.map((file) => file.path), [
        'lib/.impl/hidden.dart',
        'lib/main.dart',
      ]);
      expect(outOfAnalysis.files.map((file) => file.path), ['lib/main.dart']);
    });
  });

  group('the engine, on a project with Dart files in directories directly '
      'under the project root whose name starts with a dot,', () {
    const besideTheSource = {
      // The local history of an editor: copies of the project's own files.
      '.history/lib/main_20261120.dart': violating,
      // A checkout of an SDK that a tool keeps in the project.
      '.flutter/packages/flutter/lib/widgets.dart': violating,
      '.idea/scratches/scratch.dart': violating,
      '.config/.nested/deep.dart': violating,
      '.scratch.d/notes.dart': 'this is not Dart at all',
    };

    test('judges none of them, whatever the directory is named, and does '
        'not fail on what does not compile there', () async {
      final result = await judge(besideTheSource);

      expect(result.files.map((file) => file.path), [
        'lib/.impl/hidden.dart',
        'lib/main.dart',
      ]);
      expect(result.compileErrors, isEmpty);
      expect(result.violations.map(place), violationsInHidden);
    });

    test('judges nothing for such a path among the paths it is given, as '
        'for a path in a directory of tools', () async {
      final result = await judge(
        besideTheSource,
        paths: ['.history', '.flutter/packages/flutter/lib/widgets.dart'],
      );

      expect(result.files, isEmpty);
      expect(result.violations, isEmpty);
      expect(result.verdict, Verdict.pass);
    });

    test('still judges a directory whose name starts with a dot below a '
        'directory that has no such name, and a Dart file directly under '
        'the project root whose own name starts with a dot', () async {
      final result = await judge({
        ...besideTheSource,
        'example/.generated/routes.dart': violating,
        'tool/.cache/x/.y/deep.dart': violating,
        '.hidden.dart': violating,
      });

      expect(result.files.map((file) => file.path), [
        '.hidden.dart',
        'example/.generated/routes.dart',
        'lib/.impl/hidden.dart',
        'lib/main.dart',
        'tool/.cache/x/.y/deep.dart',
      ]);
    });
  });

  group('the engine, on a project with Dart files in the directories of '
      'tools and of version control,', () {
    const notOfTheProject = {
      '.dart_tool/build/generated/registrant.dart': violating,
      'example/.dart_tool/build/generated/registrant.dart': violating,
      'packages/inner/.git/hooks/check.dart': violating,
      '.git/hooks/check.dart': violating,
      '.hg/store/check.dart': violating,
      '.svn/pristine/check.dart': violating,
      '.pub-cache/hosted/pub.dev/other-1.0.0/lib/other.dart': violating,
      '.fvm/flutter_sdk/packages/flutter/lib/widgets.dart': violating,
      'ios/.symlinks/plugins/other/lib/other.dart': violating,
      'linux/flutter/ephemeral/.plugin_symlinks/other/lib/other.dart':
          violating,
    };

    test('judges none of them', () async {
      final result = await judge(notOfTheProject);

      expect(result.files.map((file) => file.path), [
        'lib/.impl/hidden.dart',
        'lib/main.dart',
      ]);
    });

    test('judges nothing for such a path among the paths it is given, as '
        'for a path the configuration excludes', () async {
      final result = await judge(
        notOfTheProject,
        paths: ['.dart_tool', 'ios/.symlinks/plugins/other/lib/other.dart'],
      );

      expect(result.files, isEmpty);
      expect(result.violations, isEmpty);
      expect(result.verdict, Verdict.pass);
    });
  });
}
