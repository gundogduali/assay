/// Where the `assay_cli` package and its fixture projects are on disk.
library;

import 'dart:isolate';

import 'package:path/path.dart' as p;

/// The root directory of the fixture project named [name].
String fixtureProject(String name) =>
    p.join(packageRoot(), 'test', 'fixtures', name);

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
