import 'package:test/test.dart';

// The release checks are scripts of the workspace and in no package, so
// what they are built of is reached by its path.
import '../../../../tool/release/trace_checks.dart';

// The texts below are joined from parts when the tests run, so that
// nothing in this file holds what the checks look for, also with its
// adjacent string literals joined.
final String _oldRoute = ['dart run ', 'assay_cli:assay check'].join();
final String _oldAddress = [
  'include: package:',
  'assay/recommended.yaml',
].join();

void main() {
  group('the old install route', () {
    test('is found where the program runs from a dependency of the '
        'project, by any of the three commands', () {
      for (final text in [
        _oldRoute,
        ['flutter pub run ', 'assay_cli:assay gate'].join(),
        ['dart pub run ', 'assay_cli'].join(),
      ]) {
        expect(placesOf(oldInstallRoutePattern, 'a.md', 'first\n  $text\n'), [
          (file: 'a.md', line: 2, column: 3),
        ], reason: text);
      }
    });

    test('is found in Dart split over string literals that stand next to '
        'each other, at the place where it starts', () {
      final source = [
        'void main() {\n',
        "  print('Run: dart run '\n",
        "      'assay_cli:assay check');\n",
        ['  print("Use dart " r"run " "assay', '_cli");\n'].join(),
        '}\n',
      ].join();

      expect(placesOf(oldInstallRoutePattern, 'a.dart', source), [
        (file: 'a.dart', line: 2, column: 15),
        (file: 'a.dart', line: 4, column: 14),
      ]);
      expect(placesOf(oldInstallRoutePattern, 'a.md', source), isEmpty);
    });

    test('is not the route of a global activation, nor its fallback', () {
      for (final text in [
        'dart pub global activate assay_cli',
        'dart pub global run assay_cli:assay gate --agent claude-code',
        'assay check',
      ]) {
        expect(placesOf(oldInstallRoutePattern, 'a.md', text), isEmpty);
      }
    });
  });

  group('the old layout', () {
    test('is found where a preset is addressed in the package of the '
        'plugin', () {
      expect(placesOf(oldPresetAddressPattern, 'a.yaml', _oldAddress), [
        (file: 'a.yaml', line: 1, column: 10),
      ]);
    });

    test('is not a preset of assay_lints, nor a library of assay', () {
      for (final text in [
        'include: package:assay_lints/recommended.yaml',
        "final a = 'package:assay/'; final b = '.yaml';",
        "import 'package:assay/assay.dart';",
      ]) {
        expect(placesOf(oldPresetAddressPattern, 'a.dart', text), isEmpty);
      }
    });

    test('is a project or an example that lists assay or assay_cli among '
        'its dependencies of any kind', () {
      const pubspec = {
        'name': 'example',
        'dev_dependencies': {'assay_lints': '^1.0.0', 'assay': '^1.0.0'},
        'dependency_overrides': {
          'assay_cli': {'path': '../assay_cli'},
        },
      };

      expect(projectDependencyProblems('p/pubspec.yaml', pubspec, 'assay'), [
        'p/pubspec.yaml lists assay under dev_dependencies.',
      ]);
      expect(
        projectDependencyProblems('p/pubspec.yaml', pubspec, 'assay_cli'),
        ['p/pubspec.yaml lists assay_cli under dependency_overrides.'],
      );
      expect(
        projectDependencyProblems('p/pubspec.yaml', {
          'dev_dependencies': {'assay_lints': '^1.0.0'},
        }, 'assay'),
        isEmpty,
      );
    });

    test('is looked for in the pubspecs that Markdown shows as examples, '
        'and not in other YAML it shows', () {
      const markdown =
          '# Example\n\n'
          '```yaml\ndev_dependencies:\n  assay: ^1.0.0\n```\n\n'
          '```yaml\nassay:\n  rules:\n    avoid_late: false\n```\n\n'
          '```sh\ndart pub add dev:assay_lints\n```\n';

      expect(examplePubspecsIn(markdown), [
        {
          'dev_dependencies': {'assay': '^1.0.0'},
        },
      ]);
    });

    test('is looked for in indented blocks and in blocks fenced with '
        'tildes', () {
      const markdown =
          '1. Add it:\n\n'
          '   ```yaml\n   dev_dependencies:\n     assay: ^1.0.0\n   ```\n\n'
          '~~~yml\ndependencies:\n  assay_cli: ^1.0.0\n~~~\n';

      expect(examplePubspecsIn(markdown), [
        {
          'dev_dependencies': {'assay': '^1.0.0'},
        },
        {
          'dependencies': {'assay_cli': '^1.0.0'},
        },
      ]);
    });
  });
}
