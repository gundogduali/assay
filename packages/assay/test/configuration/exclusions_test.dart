import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  final optionsFile = Uri.parse('file:///project/analysis_options.yaml');
  final rules = RuleRegistry(const [AvoidNonNullAssertion()]);

  /// The preset file the `assay_lints` package of these tests ships.
  const presetFiles = {
    'package:assay_lints/core.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_non_null_assertion: true
''',
  };

  /// The excluded paths of a project whose root options file holds [text].
  /// [included] holds the text of every other options file, by address.
  Exclusions exclusionsOf(
    String text, {
    Map<String, String> included = const {},
  }) {
    final configuration = readConfiguration(
      optionsFile: optionsFile,
      text: text,
      readIncluded: (address) => {...presetFiles, ...included}['$address'],
      rules: rules,
    );
    expect(configuration.errors, isEmpty);
    return Exclusions(
      configuration,
      pathOf: (address) => switch (address.scheme) {
        'file' => address.toFilePath(windows: false),
        'package' => '/cache/${address.path}',
        _ => null,
      },
      pathContext: p.posix,
    );
  }

  // The project of each test adopts a preset that switches the one rule on.
  const adoptsPreset = 'include: package:assay_lints/core.yaml\n';

  group('the excluded paths of a configuration', () {
    test('hold the generated files when the project sets no '
        '`assay.exclude`', () {
      final exclusions = exclusionsOf(adoptsPreset);

      expect(exclusions.excludesFile('/project/lib/model.g.dart'), isTrue);
      expect(
        exclusions.excludesFile('/project/lib/model.freezed.dart'),
        isTrue,
      );
      expect(exclusions.excludesFile('/project/lib/model.dart'), isFalse);
    });

    test('hold the paths of `assay.exclude`, relative to the project '
        'root', () {
      final exclusions = exclusionsOf('''
$adoptsPreset
assay:
  exclude: ["lib/legacy/**"]
''');

      expect(exclusions.excludesFile('/project/lib/legacy/old.dart'), isTrue);
      expect(exclusions.excludesFile('/project/lib/current.dart'), isFalse);
    });

    test("leave the generated files in when the project's own list "
        'replaces the default', () {
      final exclusions = exclusionsOf('''
$adoptsPreset
assay:
  exclude: ["lib/legacy/**"]
''');

      expect(exclusions.excludesFile('/project/lib/model.g.dart'), isFalse);
    });

    test('read `assay.exclude` of an included file relative to the project '
        'root as well', () {
      final exclusions = exclusionsOf(
        'include: package:shared/options.yaml\n',
        included: {
          'package:shared/options.yaml':
              '''
$adoptsPreset
assay:
  exclude: ["test/**"]
''',
        },
      );

      expect(exclusions.excludesFile('/project/test/a_test.dart'), isTrue);
      expect(
        exclusions.excludesFile('/cache/shared/test/a_test.dart'),
        isFalse,
      );
    });

    test('hold the paths of `analyzer.exclude`', () {
      final exclusions = exclusionsOf('''
$adoptsPreset
analyzer:
  exclude:
    - build/**
''');

      expect(exclusions.excludesFile('/project/build/out.dart'), isTrue);
      expect(exclusions.excludesFile('/project/lib/out.dart'), isFalse);
    });

    test('read `analyzer.exclude` of an included file relative to the '
        'directory of that file', () {
      final exclusions = exclusionsOf(
        'include: tool/options.yaml\n',
        included: {
          'file:///project/tool/options.yaml':
              '''
$adoptsPreset
analyzer:
  exclude:
    - scratch/**
''',
        },
      );

      expect(exclusions.excludesFile('/project/tool/scratch/a.dart'), isTrue);
      expect(exclusions.excludesFile('/project/scratch/a.dart'), isFalse);
    });

    test("hold a rule's own `exclude` for that rule only", () {
      final exclusions = exclusionsOf('''
$adoptsPreset
assay:
  rules:
    avoid_non_null_assertion: {exclude: ["lib/interop/**"]}
''');

      expect(
        exclusions.excludesFileFor(
          'avoid_non_null_assertion',
          '/project/lib/interop/ffi.dart',
        ),
        isTrue,
      );
      expect(
        exclusions.excludesFileFor(
          'avoid_non_null_assertion',
          '/project/lib/a.dart',
        ),
        isFalse,
      );
      expect(exclusions.excludesFile('/project/lib/interop/ffi.dart'), isFalse);
      expect(
        exclusions.excludesFileFor('other_rule', '/project/lib/interop/a.dart'),
        isFalse,
      );
    });

    test('exclude nothing by a file whose address is of no file', () {
      final configuration = readConfiguration(
        optionsFile: optionsFile,
        text:
            '''
$adoptsPreset
analyzer:
  exclude:
    - lib/**
''',
        readIncluded: (address) => presetFiles['$address'],
        rules: rules,
      );
      final exclusions = Exclusions(
        configuration,
        pathOf: (_) => null,
        pathContext: p.posix,
      );

      expect(exclusions.excludesFile('/project/lib/a.dart'), isFalse);
      expect(exclusions.excludesFile('/project/lib/a.g.dart'), isFalse);
    });
  });
}
