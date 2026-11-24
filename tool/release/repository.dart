/// What the release checks read of the repository: its files, their text,
/// the pubspecs and the preset files.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// How far into a file git looks for a zero byte to tell that it is not
/// text, and so does this script.
const _textProbeLength = 8000;

/// The files of the repository at [root], by their paths with forward
/// slashes: those git tracks and those it would add, which no ignore file
/// ignores, that are on disk.
///
/// Throws a [StateError] where git cannot list them, as outside a
/// repository.
List<String> repositoryFiles(String root) {
  final listing = Process.runSync('git', [
    'ls-files',
    '-z',
    '--cached',
    '--others',
    '--exclude-standard',
  ], workingDirectory: root);
  if (listing.exitCode != 0) {
    throw StateError(
      'git cannot list the files of $root: ${'${listing.stderr}'.trim()}',
    );
  }
  return {
    for (final file in '${listing.stdout}'.split('\x00'))
      if (file.isNotEmpty && File(fileAt(root, file)).existsSync()) file,
  }.toList()..sort();
}

/// The path on disk of [file], a path in the repository at [root] with
/// forward slashes.
String fileAt(String root, String file) =>
    p.joinAll([root, ...p.posix.split(file)]);

/// The text of [file] in the repository at [root], or null where it is not
/// text: where a zero byte is among its first bytes, as git tells.
String? textOf(String root, String file) {
  final bytes = File(fileAt(root, file)).readAsBytesSync();
  final probe = bytes.length < _textProbeLength
      ? bytes
      : bytes.sublist(0, _textProbeLength);
  if (probe.contains(0)) return null;
  return utf8.decode(bytes, allowMalformed: true);
}

/// The bytes of [file] in the repository at [root], each as the one
/// character of its value, so that ASCII text among them can be searched.
String bytesOf(String root, String file) =>
    latin1.decode(File(fileAt(root, file)).readAsBytesSync());

/// The YAML content of [file] in the repository at [root], as YAML maps,
/// lists and scalars; null where it is no YAML.
Object? yamlOf(String root, String file) {
  try {
    return loadYaml(File(fileAt(root, file)).readAsStringSync());
  } on YamlException {
    return null;
  }
}

/// The pubspec of the package [package], a path in the repository at
/// [root], as a map.
Map<Object?, Object?> pubspecOf(String root, String package) =>
    switch (yamlOf(root, p.posix.join(package, 'pubspec.yaml'))) {
      final Map<Object?, Object?> pubspec => pubspec,
      _ => const {},
    };

/// The members of the workspace at [root], each by its path in the
/// repository.
List<String> workspaceMembers(String root) => [
  if (pubspecOf(root, '.')['workspace'] case final List<Object?> members)
    ...members.whereType<String>(),
];
