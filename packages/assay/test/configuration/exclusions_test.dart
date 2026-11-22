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
  /// [included] holds the text of every other options file, by address, and
  /// [packageRoots] the directories that hold a pubspec.
  Exclusions exclusionsOf(
    String text, {
    Map<String, String> included = const {},
    Set<String> packageRoots = const {},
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
      isPackageRoot: packageRoots.contains,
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

    test('take a path glob that ends in a slash as the directory it '
        'names, under `analyzer.exclude`, under `assay.exclude` and for a '
        'rule alike', () {
      final exclusions = exclusionsOf('''
$adoptsPreset
analyzer:
  exclude: ["build/"]
assay:
  exclude: ["lib/generated/"]
  rules:
    avoid_non_null_assertion: {exclude: ["lib/interop/"]}
''');

      expect(exclusions.excludesFile('/project/build/out.dart'), isTrue);
      expect(
        exclusions.excludesFile('/project/lib/generated/api.dart'),
        isTrue,
      );
      expect(exclusions.excludesFile('/project/lib/api.dart'), isFalse);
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

  group('the excluded paths of a configuration, in a project that holds '
      'packages below its root,', () {
    // A pub workspace: the root options file is beside the pubspec of the
    // workspace, and each member package has a pubspec of its own.
    const workspace = {'/project', '/project/packages/a', '/project/example'};
    const silentInTests =
        '''
$adoptsPreset
assay:
  exclude: ["generated/**"]
  rules:
    avoid_non_null_assertion: {exclude: ["test/**"]}
''';
    bool silent(Exclusions exclusions, String path) =>
        exclusions.excludesFileFor('avoid_non_null_assertion', path);

    test("read a rule's `exclude` from the root of the package a file is "
        'in: `test/**` covers the test directory of each package, and of '
        'the project root as before', () {
      final exclusions = exclusionsOf(silentInTests, packageRoots: workspace);

      expect(
        silent(exclusions, '/project/packages/a/test/a_test.dart'),
        isTrue,
      );
      expect(
        silent(exclusions, '/project/example/test/deep/b_test.dart'),
        isTrue,
      );
      expect(silent(exclusions, '/project/test/c_test.dart'), isTrue);
      expect(silent(exclusions, '/project/packages/a/lib/a.dart'), isFalse);
      expect(
        silent(exclusions, '/project/packages/a/lib/test/a.dart'),
        isFalse,
      );
    });

    test('read `assay.exclude` from the root of the package a file is in '
        'as well', () {
      final exclusions = exclusionsOf(silentInTests, packageRoots: workspace);

      expect(
        exclusions.excludesFile('/project/packages/a/generated/api.dart'),
        isTrue,
      );
      expect(exclusions.excludesFile('/project/generated/api.dart'), isTrue);
      expect(
        exclusions.excludesFile('/project/packages/a/lib/generated/api.dart'),
        isFalse,
      );
    });

    test('do not read it from a directory that is no root of a package: '
        'without a pubspec, a directory named like a package is a '
        'directory of the project', () {
      final exclusions = exclusionsOf(
        silentInTests,
        packageRoots: {'/project'},
      );

      expect(
        silent(exclusions, '/project/packages/a/test/a_test.dart'),
        isFalse,
      );
      expect(silent(exclusions, '/project/test/c_test.dart'), isTrue);
    });

    test('still read it from the project root for a file of such a '
        'package: a path glob that names the directory of the package '
        'covers the package', () {
      final exclusions = exclusionsOf('''
$adoptsPreset
assay:
  exclude: ["example/**"]
  rules:
    avoid_non_null_assertion: {exclude: ["packages/a/lib/interop/**"]}
''', packageRoots: workspace);

      expect(exclusions.excludesFile('/project/example/lib/main.dart'), isTrue);
      expect(
        silent(exclusions, '/project/packages/a/lib/interop/ffi.dart'),
        isTrue,
      );
      expect(silent(exclusions, '/project/packages/a/lib/a.dart'), isFalse);
    });

    test('read it from the root of every package between the project root '
        'and a file: a package inside the test directory of another, such '
        'as a fixture project, stays covered by `test/**` of the package '
        'around it', () {
      final exclusions = exclusionsOf(
        silentInTests,
        packageRoots: {
          ...workspace,
          '/project/packages/a/test/fixtures/sample',
        },
      );

      expect(
        silent(
          exclusions,
          '/project/packages/a/test/fixtures/sample/lib/sample.dart',
        ),
        isTrue,
      );
    });

    test('never read it from a package above the project root, nor for a '
        'file outside the project', () {
      final exclusions = exclusionsOf(
        '''
$adoptsPreset
assay:
  rules:
    avoid_non_null_assertion: {exclude: ["project/**", "test/**"]}
''',
        packageRoots: {'/', '/other', '/project/packages/a'},
      );

      expect(silent(exclusions, '/project/lib/a.dart'), isFalse);
      expect(silent(exclusions, '/project/packages/a/lib/a.dart'), isFalse);
      expect(silent(exclusions, '/other/test/a_test.dart'), isFalse);
      expect(
        silent(exclusions, '/project/packages/a/test/a_test.dart'),
        isTrue,
      );
    });

    test('leave `analyzer.exclude` relative to the directory of the file '
        'that declares it, as the analyzer reads it', () {
      final exclusions = exclusionsOf('''
$adoptsPreset
analyzer:
  exclude:
    - build/**
''', packageRoots: workspace);

      expect(exclusions.excludesFile('/project/build/out.dart'), isTrue);
      expect(
        exclusions.excludesFile('/project/packages/a/build/out.dart'),
        isFalse,
      );
    });
  });
}
