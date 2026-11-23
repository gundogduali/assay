/// A copy of a fixture project in a temporary directory, for the tests that
/// change a fixture before they judge it.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fixtures.dart';
import 'hosts.dart';

/// Copies the fixture project named [fixture] to a temporary directory
/// outside the project, resolves the packages of the copy and returns its
/// root directory. The directory is deleted when the tests of the group, or
/// the test, that asked for it are over.
///
/// The copy names by their absolute paths what the fixture names by paths
/// relative to itself: the packages its pubspec takes by path, and the
/// file its root options file includes.
///
/// Every copy of one fixture is at the same path, unless [name] names the
/// copy: then every copy of that name is. The analysis server compiles
/// assay's plugin once for each project root it sees, which takes ten
/// seconds and more, and keeps what it compiled: at a path of its own each
/// copy would pay that again. Tests that run side by side, in files of
/// their own, name their copies of one fixture apart. The path is one for
/// this checkout of assay, so that the tests of two checkouts can run at
/// the same time.
Future<String> copyOfFixture(String fixture, {String? name}) async {
  final checkout = sha256.convert(utf8.encode(packageRoot())).toString();
  final copy = Directory(
    p.join(
      Directory.systemTemp.resolveSymbolicLinksSync(),
      'assay_${name ?? fixture}_${checkout.substring(0, 12)}',
    ),
  );
  if (copy.existsSync()) copy.deleteSync(recursive: true);
  addTearDown(() => copy.deleteSync(recursive: true));

  final root = fixtureProject(fixture);
  final relative = RegExp(r'^(\s*(?:path|include):\s*)(\.\./\S+)$');
  for (final file in Directory(root).listSync(recursive: true)) {
    if (file is! File) continue;
    final path = p.relative(file.path, from: root);
    // What the Dart tools wrote for the fixture is theirs for the fixture.
    if (p.split(path).first == '.dart_tool' || path == 'pubspec.lock') continue;
    final text = file.readAsStringSync();
    final target = File(p.join(copy.path, path));
    target.parent.createSync(recursive: true);
    target.writeAsStringSync(
      p.extension(path) == '.yaml'
          ? LineSplitter.split(text)
                .map(
                  (line) => line.replaceFirstMapped(
                    relative,
                    (match) =>
                        '${match[1]}'
                        '${p.normalize(p.join(root, p.joinAll(p.posix.split(match[2] ?? ''))))}',
                  ),
                )
                .map((line) => '$line\n')
                .join()
          : text,
    );
  }
  await resolveProjectAt(copy.path);
  return copy.path;
}
