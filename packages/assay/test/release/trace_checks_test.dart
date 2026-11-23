import 'package:test/test.dart';

// The release checks are scripts of the workspace and in no package, so
// what they are built of is reached by its path.
import '../../../../tool/release/trace_checks.dart';

// The texts below are written in two parts, so that no line of this file
// holds what the checks look for.
const _oldRoute =
    'dart run '
    'assay_cli:assay check';
const _oldAddress =
    'include: package:'
    'assay/recommended.yaml';

void main() {
  group('the old install route', () {
    test('is found where the program runs from a dependency of the '
        'project, by any of the three commands', () {
      for (final text in [
        _oldRoute,
        'flutter pub run '
            'assay_cli:assay gate',
        'dart pub run '
            'assay_cli',
      ]) {
        expect(placesOf(oldInstallRoutePattern, 'a.md', 'first\n  $text\n'), [
          (file: 'a.md', line: 2, column: 3),
        ], reason: text);
      }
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
  });
}
