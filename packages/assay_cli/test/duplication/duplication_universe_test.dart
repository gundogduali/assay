/// Which Dart files of a project the detection of duplicated code reads:
/// those under `lib/` of each package that assay judges, outside the
/// check's own excluded paths. Each project is a temporary one on disk.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/duplication/duplication_universe.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_runs.dart';
import '../support/temporary_project.dart';

const _code = 'int a = 1;\n';

/// The files of the project: a package with a nested package, and a
/// nested package whose pubspec names no package.
const Map<String, String> _files = {
  ...publishablePackage,
  'analysis_options.yaml':
      '${adoptsCore}analyzer:\n  exclude:\n    - lib/ignored/**\n',
  'lib/x.dart': _code,
  'lib/src/deep/z.dart': _code,
  'lib/x.g.dart': _code,
  'lib/ignored/i.dart': _code,
  'lib/legacy/old.dart': _code,
  'bin/main.dart': _code,
  'test/x_test.dart': _code,
  'tool/build.dart': _code,
  'packages/a/pubspec.yaml': 'name: a\n',
  'packages/a/lib/y.dart': _code,
  'packages/a/test/y_test.dart': _code,
  'packages/a/example/pubspec.yaml': 'name: example\npublish_to: none\n',
  'packages/a/example/lib/main.dart': _code,
  'packages/a/doc/lib/snippet.dart': _code,
  'packages/broken/pubspec.yaml': 'publish_to: none\n',
  'packages/broken/lib/w.dart': _code,
};

/// The universe of the project at [root], whose check excludes what
/// [excluded] says, asked by the paths of files relative to the root.
_Universe _universeOf(String root, {bool Function(String file)? excluded}) {
  final project = Project(root);
  addTearDown(project.dispose);
  final configuration = project.readConfiguration(ruleRegistry);
  return _Universe(
    project,
    DuplicationUniverse(
      project,
      project.exclusionsOf(configuration),
      ProjectPackages(project),
      excludedForTheCheck: (path) =>
          excluded?.call(project.relativePath(path)) ?? false,
    ),
  );
}

/// A universe, asked by the paths of files relative to the project root
/// with forward slashes.
final class _Universe {
  _Universe(this._project, this._universe);

  final Project _project;
  final DuplicationUniverse _universe;

  bool includes(String file) =>
      _universe.includes(_project.absolutePath(p.joinAll(p.posix.split(file))));

  List<String> files() => [
    for (final path in _universe.files()) _project.relativePath(path),
  ];
}

void main() {
  group('the files the detection of duplicated code reads', () {
    late String root;

    setUpAll(() async {
      root = await temporaryProject(_files);
    });

    test('are the Dart files under lib/ of each package, nested packages '
        'and an example package among them', () {
      final universe = _universeOf(root);

      expect(universe.files(), [
        'lib/legacy/old.dart',
        'lib/src/deep/z.dart',
        'lib/x.dart',
        'packages/a/example/lib/main.dart',
        'packages/a/lib/y.dart',
      ]);
    });

    test('are none of the tests, programs and tools, and none in a '
        'directory named lib below the root of a package', () {
      final universe = _universeOf(root);

      for (final file in [
        'bin/main.dart',
        'test/x_test.dart',
        'tool/build.dart',
        'packages/a/test/y_test.dart',
        'packages/a/doc/lib/snippet.dart',
      ]) {
        expect(universe.includes(file), isFalse, reason: file);
      }
    });

    test('are none in an excluded path of assay or of the analyzer', () {
      final universe = _universeOf(root);

      expect(universe.includes('lib/x.g.dart'), isFalse);
      expect(universe.includes('lib/ignored/i.dart'), isFalse);
    });

    test('are none in a package whose type is not known', () {
      final universe = _universeOf(root);

      expect(universe.includes('packages/broken/lib/w.dart'), isFalse);
    });

    test("are none that the check's own excluded paths cover", () {
      final universe = _universeOf(
        root,
        excluded: (file) => file.startsWith('lib/legacy/'),
      );

      expect(universe.includes('lib/legacy/old.dart'), isFalse);
      expect(universe.includes('lib/x.dart'), isTrue);
    });

    test('are none outside the project', () {
      final universe = _universeOf(root);

      expect(universe.includes('../elsewhere/lib/x.dart'), isFalse);
    });
  });
}
