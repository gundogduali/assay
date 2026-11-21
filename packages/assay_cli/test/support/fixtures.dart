/// Where the `assay_cli` package and its fixture projects are on disk.
library;

import 'dart:isolate';

import 'package:path/path.dart' as p;

/// The root directory of the fixture project named [name].
String fixtureProject(String name) =>
    p.join(packageRoot(), 'test', 'fixtures', name);

/// The root directory of assay's workspace, which holds its packages and
/// the development variants of the presets.
String workspaceRoot() => p.dirname(p.dirname(packageRoot()));

/// The root directory of the `assay_lints` package of this workspace, which
/// ships the presets.
String presetPackageRoot() =>
    p.join(workspaceRoot(), 'packages', 'assay_lints');

/// The address of the development variant of the preset named [preset], as
/// `config` and a result name a file outside the project.
String developmentVariantAddress(String preset) => p
    .toUri(p.join(workspaceRoot(), 'development_variants', '$preset.yaml'))
    .toString();

/// The root directory of the `assay_cli` package.
String packageRoot() {
  final library = Isolate.resolvePackageUriSync(
    Uri.parse('package:assay_cli/assay_cli.dart'),
  );
  if (library == null) {
    throw StateError('The test runs without a package configuration.');
  }
  return p.dirname(p.dirname(library.toFilePath()));
}
