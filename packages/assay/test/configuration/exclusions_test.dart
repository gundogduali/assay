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

  /// The excluded paths of a project whose root options file holds [text],
  /// on a file system that answers as [files] does. [included] holds the
  /// text of every other options file, by address. The root options file
  /// is at [at], which is the one of `/project` unless given.
  Exclusions exclusionsOn(
    FileSystemAnswers files,
    String text, {
    Map<String, String> included = const {},
    Uri? at,
  }) {
    final configuration = readConfiguration(
      optionsFile: at ?? optionsFile,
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
      files: files,
      pathContext: p.posix,
    );
  }

  /// The excluded paths of a project whose root options file holds [text],
  /// on a file system where [packageRoots] are the directories that hold a
  /// pubspec and no file can be read. [included] and [at] are as for
  /// [exclusionsOn].
  Exclusions exclusionsOf(
    String text, {
    Map<String, String> included = const {},
    Set<String> packageRoots = const {},
    Uri? at,
  }) => exclusionsOn(
    FileSystemAnswers(isPackageRoot: packageRoots.contains),
    text,
    included: included,
    at: at,
  );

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

    test('read `assay.exclude` of an included file from the project root, '
        'and from the directory of that file as well', () {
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
      expect(exclusions.excludesFile('/project/lib/a.dart'), isFalse);
      expect(exclusions.excludesFile('/cache/shared/test/a_test.dart'), isTrue);
      expect(exclusions.excludesFile('/cache/other/test/a_test.dart'), isFalse);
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

    test("hold an asset check's own `exclude` for that check only", () {
      final exclusions = exclusionsOf('''
$adoptsPreset
assay:
  assets:
    unused_assets: {exclude: ["assets/flags/**"]}
''');

      expect(
        exclusions.excludesFileForAssetCheck(
          AssetCheck.unusedAssets,
          '/project/assets/flags/de.png',
        ),
        isTrue,
      );
      expect(
        exclusions.excludesFileForAssetCheck(
          AssetCheck.unusedAssets,
          '/project/assets/logo.png',
        ),
        isFalse,
      );
      expect(
        exclusions.excludesFileForAssetCheck(
          AssetCheck.oversizedAssets,
          '/project/assets/flags/de.png',
        ),
        isFalse,
      );
      expect(
        exclusions.excludesFileForCheck(
          CrossFileCheck.unusedFiles,
          '/project/assets/flags/de.png',
        ),
        isFalse,
      );
      expect(exclusions.excludesFile('/project/assets/flags/de.png'), isFalse);
    });

    test("hold a cross-file check's own `exclude` for that check only", () {
      final exclusions = exclusionsOf('''
$adoptsPreset
assay:
  cross_file:
    unused_files: {exclude: ["lib/scripts/**"]}
''');

      expect(
        exclusions.excludesFileForCheck(
          CrossFileCheck.unusedFiles,
          '/project/lib/scripts/seed.dart',
        ),
        isTrue,
      );
      expect(
        exclusions.excludesFileForCheck(
          CrossFileCheck.unusedFiles,
          '/project/lib/a.dart',
        ),
        isFalse,
      );
      expect(
        exclusions.excludesFileForCheck(
          CrossFileCheck.unusedCode,
          '/project/lib/scripts/seed.dart',
        ),
        isFalse,
      );
      expect(
        exclusions.excludesFile('/project/lib/scripts/seed.dart'),
        isFalse,
      );
    });

    test("hold a project-file check's own `exclude` for that check only, "
        'apart from the asset check of the same path', () {
      final exclusions = exclusionsOf('''
$adoptsPreset
assay:
  project_files:
    secret_in_shipped_file: {exclude: ["assets/fixtures/**"]}
''');

      expect(
        exclusions.excludesFileForProjectFileCheck(
          ProjectFileCheck.secretInShippedFile,
          '/project/assets/fixtures/.env',
        ),
        isTrue,
      );
      expect(
        exclusions.excludesFileForProjectFileCheck(
          ProjectFileCheck.secretInShippedFile,
          '/project/assets/config.json',
        ),
        isFalse,
      );
      expect(
        exclusions.excludesFileForProjectFileCheck(
          ProjectFileCheck.debuggableApp,
          '/project/assets/fixtures/.env',
        ),
        isFalse,
      );
      expect(
        exclusions.excludesFileForAssetCheck(
          AssetCheck.unusedAssets,
          '/project/assets/fixtures/.env',
        ),
        isFalse,
      );
      expect(exclusions.excludesFile('/project/assets/fixtures/.env'), isFalse);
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

  group('the excluded paths of a configuration, for a Dart file that '
      'declares itself generated code in its leading comment,', () {
    const header = '// GENERATED CODE - DO NOT MODIFY BY HAND\n';
    const mapper = '/project/lib/model.mapper.dart';
    const files = {
      mapper: '$header// ignore_for_file: unused_element\n\nclass Model {}\n',
      '/project/lib/model.dart': '// The model.\n\nclass Model {}\n',
      '/project/lib/late.dart': 'class Late {}\n$header',
      '/project/assets/notes.txt': header,
    };

    /// The excluded paths of a project whose root options file holds
    /// [text], on a file system that holds [files].
    Exclusions readingFiles(String text) => exclusionsOn(
      FileSystemAnswers(leadingTextOf: (path) => files[path]),
      text,
    );

    test('exclude it, whatever its name, as the default excludes a '
        'generated file by its name', () {
      final exclusions = readingFiles(adoptsPreset);

      expect(exclusions.excludesFile(mapper), isTrue);
      expect(exclusions.excludesFile('/project/lib/model.dart'), isFalse);
      expect(exclusions.excludesFile('/project/lib/late.dart'), isFalse);
    });

    test("still exclude it where the project's own `assay.exclude` replaces "
        'the default, and where that list is empty', () {
      for (final own in ['["lib/legacy/**"]', '[]']) {
        final exclusions = readingFiles('''
$adoptsPreset
assay:
  exclude: $own
''');

        expect(exclusions.excludesFile(mapper), isTrue, reason: own);
        expect(
          exclusions.excludesFile('/project/lib/model.g.dart'),
          isFalse,
          reason: own,
        );
      }
    });

    test('read the text that the caller holds in place of the file', () {
      final exclusions = readingFiles(adoptsPreset);

      expect(
        exclusions.excludesFile('/project/lib/model.dart', text: header),
        isTrue,
      );
      expect(
        exclusions.excludesFile(mapper, text: 'class Model {}\n'),
        isFalse,
      );
    });

    test('exclude no file that is not a Dart file, and none that cannot be '
        'read', () {
      final exclusions = readingFiles(adoptsPreset);

      expect(exclusions.excludesFile('/project/assets/notes.txt'), isFalse);
      expect(exclusions.excludesFile('/project/lib/missing.dart'), isFalse);
    });

    test("leave a rule's own `exclude` as it is, which says where a single "
        'rule is silent', () {
      final exclusions = readingFiles(adoptsPreset);

      expect(
        exclusions.excludesFileFor('avoid_non_null_assertion', mapper),
        isFalse,
      );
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

  group('the excluded paths of a configuration, for a project that is a '
      'package of a pub workspace and includes the options file of the '
      'workspace,', () {
    // The analyzer host reads the options file at the workspace root; the
    // command line, run inside the package, reads the one of the package.
    const packageRoots = {'/ws', '/ws/packages/a', '/ws/packages/a/example'};
    final atTheWorkspace = Uri.parse('file:///ws/analysis_options.yaml');
    final atThePackage = Uri.parse(
      'file:///ws/packages/a/analysis_options.yaml',
    );
    const ofTheWorkspace =
        '''
$adoptsPreset
assay:
  exclude: ["packages/a/lib/x/**", "example/gen/**", "generated/**"]
  rules:
    avoid_non_null_assertion:
      exclude: ["packages/a/lib/y/**", "test/**"]
''';

    Exclusions inTheWorkspace() => exclusionsOf(
      ofTheWorkspace,
      packageRoots: packageRoots,
      at: atTheWorkspace,
    );
    Exclusions inThePackage() => exclusionsOf(
      'include: ../../analysis_options.yaml\n',
      included: {'$atTheWorkspace': ofTheWorkspace},
      packageRoots: packageRoots,
      at: atThePackage,
    );

    test('read a path glob that the options file of the workspace sets '
        'from the directory of that file as well: one that names the '
        'package from the workspace root covers the same files as it '
        'does at the workspace root', () {
      final exclusions = inThePackage();

      expect(exclusions.excludesFile('/ws/packages/a/lib/x/gen.dart'), isTrue);
      expect(exclusions.excludesFile('/ws/packages/a/lib/a.dart'), isFalse);
      expect(
        exclusions.excludesFileFor(
          'avoid_non_null_assertion',
          '/ws/packages/a/lib/y/z.dart',
        ),
        isTrue,
      );
      expect(
        exclusions.excludesFileFor(
          'avoid_non_null_assertion',
          '/ws/packages/a/lib/a.dart',
        ),
        isFalse,
      );
    });

    test('read it from the root of every package between that directory '
        'and a file as well, a package above the project root among '
        'them', () {
      expect(
        inThePackage().excludesFile('/ws/packages/a/example/gen/api.dart'),
        isTrue,
      );
      expect(
        exclusionsOf(
          'include: ../../../analysis_options.yaml\n',
          included: {'$atTheWorkspace': ofTheWorkspace},
          packageRoots: packageRoots,
          at: Uri.parse('file:///ws/packages/a/example/analysis_options.yaml'),
        ).excludesFile('/ws/packages/a/example/gen/api.dart'),
        isTrue,
      );
    });

    test('exclude a file of the package exactly where the project at the '
        'workspace root excludes it', () {
      final atRoot = inTheWorkspace();
      final inPackage = inThePackage();

      for (final path in [
        '/ws/packages/a/lib/x/gen.dart',
        '/ws/packages/a/lib/y/z.dart',
        '/ws/packages/a/lib/a.dart',
        '/ws/packages/a/lib/a.g.dart',
        '/ws/packages/a/generated/api.dart',
        '/ws/packages/a/lib/generated/api.dart',
        '/ws/packages/a/test/a_test.dart',
        '/ws/packages/a/example/gen/api.dart',
        '/ws/packages/a/example/test/b_test.dart',
        '/ws/packages/a/example/lib/main.dart',
        '/ws/packages/a/packages/a/lib/x/gen.dart',
      ]) {
        expect(
          inPackage.excludesFile(path),
          atRoot.excludesFile(path),
          reason: path,
        );
        expect(
          inPackage.excludesFileFor('avoid_non_null_assertion', path),
          atRoot.excludesFileFor('avoid_non_null_assertion', path),
          reason: path,
        );
      }
    });
  });
}
