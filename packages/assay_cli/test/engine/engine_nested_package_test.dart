import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';

/// assay's engine on a project that holds packages below its root, as a pub
/// workspace does: where the path globs of assay are read from.
void main() {
  group('the engine, on a project that holds a package below its root,', () {
    const number = 'int seconds() => 5400;\n';
    final rules = RuleRegistry(const [NoMagicNumber()]);

    Future<List<String>> reportedIn(String assayKey) async {
      final project = memoryProject(
        {
          'analysis_options.yaml': '$adoptsPreset$assayKey',
          'pubspec.yaml': 'name: around\n',
          'lib/a.dart': number,
          'test/a.dart': number,
          'packages/member/pubspec.yaml': 'name: member\n',
          'packages/member/lib/a.dart': number,
          'packages/member/test/a.dart': number,
          'packages/member/generated/api.dart': number,
          'packages/other/test/a.dart': number,
        },
        rulesOn: ['no_magic_number'],
      );
      addTearDown(project.dispose);
      final result = await Engine(
        rules: rules,
      ).judge(project, project.readConfiguration(rules));
      expect(result.configuration.errors, isEmpty);
      return [for (final violation in result.violations) violation.file];
    }

    test("reads a rule's `exclude` from the root of that package as well "
        'as from the project root: the rule is silent in the test '
        'directory of each, and nowhere else', () async {
      expect(
        await reportedIn('''
assay:
  rules:
    no_magic_number: {exclude: ["test/**"]}
'''),
        [
          'lib/a.dart',
          'packages/member/generated/api.dart',
          'packages/member/lib/a.dart',
          'packages/other/test/a.dart',
        ],
      );
    });

    test('reads `assay.exclude` the same way, and still covers a directory '
        'of the package by a path glob that names it from the project '
        'root', () async {
      expect(
        await reportedIn('''
assay:
  exclude: ["generated/**", "packages/member/lib/**"]
'''),
        [
          'lib/a.dart',
          'packages/member/test/a.dart',
          'packages/other/test/a.dart',
          'test/a.dart',
        ],
      );
    });
  });
}
