/// Temporary directories and the files in them, for the tests of the agent
/// plugin. The plugin's tests have no package for paths, as the plugin has
/// none: a path here is written with the separator of the platform.
library;

import 'dart:io';

import 'package:test/test.dart';

/// The separator of the parts of a path on this platform.
final String separator = Platform.pathSeparator;

/// [parts] joined into one path with the separator of the platform.
String joinPath(List<String> parts) => parts.join(separator);

/// The absolute path of [relative], a path relative to [root] with forward
/// slashes.
String pathIn(String root, String relative) =>
    joinPath([root, ...relative.split('/')]);

/// The name of the file at [path]: its last part.
String nameOf(String path) => path.split(separator).last;

/// A new temporary directory, by the path behind every link that leads to
/// it. It is deleted when the test is over.
String temporaryDirectory() {
  final directory = Directory.systemTemp.createTempSync('assay_agent_');
  addTearDown(() => directory.deleteSync(recursive: true));
  return directory.resolveSymbolicLinksSync();
}

/// Writes [content] to the file at [path], a path relative to [root] with
/// forward slashes, and creates the directories it is in.
void writeFile(String root, String path, String content) {
  File(pathIn(root, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(content);
}

/// The path of [file], a path below [root], relative to [root] with forward
/// slashes.
String relativeTo(String root, String file) =>
    file.substring(root.length + 1).split(separator).join('/');

/// Every file below [root], by its path relative to it, with forward
/// slashes.
List<String> filesBelow(String root) => [
  for (final entity in Directory(root).listSync(recursive: true))
    if (entity is File) relativeTo(root, entity.path),
]..sort();

/// The version of the agent plugin at [plugin], as the entry point of its
/// program declares it.
String agentVersionOf(String plugin) {
  final entry = File(
    pathIn(plugin, 'dart/bin/assay_agent.dart'),
  ).readAsStringSync();
  final declared = RegExp(
    r"^const String agentVersion = '([^']*)';$",
    multiLine: true,
  ).firstMatch(entry)?.group(1);
  expect(declared, isNotNull, reason: 'the entry point declares no version');
  return declared ?? '';
}

/// Matches the name of the executable that the launcher of the agent plugin
/// at [plugin] builds: the plugin's version and a digest of its sources.
Matcher isBuiltProgramOf(String plugin) => matches(
  '^assay-agent-${RegExp.escape(agentVersionOf(plugin))}-[0-9a-f]{16}\$',
);
