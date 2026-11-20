/// Where the corpus harness, its harness test fixture and the repository
/// are on disk, and a copy of the fixture for a test to measure.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The directory of the one sample of the harness test fixture, relative to
/// the fixture's root.
const fixtureSample =
    'samples/harness-test-fixture/hand-written-none-2026-11-20-1';

/// The root directory of the `corpus_harness` package.
String packageRoot() {
  final library = Isolate.resolvePackageUriSync(
    Uri.parse('package:corpus_harness/corpus_harness.dart'),
  );
  if (library == null) {
    throw StateError('The test runs without a package configuration.');
  }
  return p.dirname(p.dirname(library.toFilePath()));
}

/// The root directory of the repository.
String repositoryRoot() => p.dirname(p.dirname(packageRoot()));

/// The harness test fixture: a directory with the layout of the corpus, and
/// in it one hand-written sample that is no corpus sample.
String fixtureCorpus() =>
    p.join(packageRoot(), 'test', 'fixtures', 'harness_test_corpus');

/// Copies the harness test fixture to a temporary directory and returns
/// that directory, in which the copy is the directory `corpus`. It is
/// deleted when the test is over.
Future<String> copyOfFixtureCorpus() async {
  final work = await Directory.systemTemp.createTemp('corpus_harness_');
  addTearDown(() => work.delete(recursive: true));
  final root = await work.resolveSymbolicLinks();
  final source = Directory(fixtureCorpus());
  await for (final entity in source.list(recursive: true)) {
    if (entity is! File) continue;
    final path = p.relative(entity.path, from: source.path);
    // A table that a run by hand left in the fixture is no part of it.
    if (p.split(path).first == 'measurements') continue;
    final copy = File(p.join(root, 'corpus', path));
    await copy.parent.create(recursive: true);
    await entity.copy(copy.path);
  }
  return root;
}
