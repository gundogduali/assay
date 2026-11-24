/// A copy of a fixture project of `assay_cli` in a project of the tests of
/// the agent plugin.
library;

import 'dart:convert';
import 'dart:io';

import 'activated_assay.dart';
import 'files.dart';

/// The root directory of the fixture project named [name] of `assay_cli`,
/// where its end-to-end tests that are not about the hooks judge it as
/// well.
String cliFixture(String name) =>
    pathIn(workspaceRoot(), 'packages/assay_cli/test/fixtures/$name');

/// Copies the project at [fixture] into [root]. The copy names by their
/// absolute paths what the fixture names by paths relative to itself: the
/// packages its pubspec takes by path, and the file its root options file
/// includes. What the Dart tools wrote for the fixture is left out.
void copyFixture(String fixture, String root) {
  final relative = RegExp(r'^(\s*(?:path|include):\s*)(\.\./\S+)$');
  final base = Uri.directory(fixture);
  for (final entity in Directory(fixture).listSync(recursive: true)) {
    if (entity is! File) continue;
    final path = relativeTo(fixture, entity.path);
    if (path.startsWith('.dart_tool/') || path == 'pubspec.lock') continue;
    final target = File(pathIn(root, path))..parent.createSync(recursive: true);
    if (!path.endsWith('.yaml')) {
      entity.copySync(target.path);
      continue;
    }
    target.writeAsStringSync(
      [
        for (final line in LineSplitter.split(entity.readAsStringSync()))
          '${line.replaceFirstMapped(relative, (match) => '${match[1]}${base.resolve(match[2] ?? '').toFilePath()}')}\n',
      ].join(),
    );
  }
}
