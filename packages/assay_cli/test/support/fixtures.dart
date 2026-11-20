/// Where the fixture projects of `assay_cli` are on disk.
library;

import 'dart:isolate';

import 'package:path/path.dart' as p;

/// The root directory of the fixture project named [name].
String fixtureProject(String name) {
  final library = Isolate.resolvePackageUriSync(
    Uri.parse('package:assay_cli/assay_cli.dart'),
  );
  if (library == null) {
    throw StateError('The test runs without a package configuration.');
  }
  final packageRoot = p.dirname(p.dirname(library.toFilePath()));
  return p.join(packageRoot, 'test', 'fixtures', name);
}
