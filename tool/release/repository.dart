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

/// The paths below [directory] of the repository at [root], with forward
/// slashes and in their order, that are symbolic links: those git tracks
/// as links, and those git tracks or would add that are links on disk,
/// whatever they lead to, a directory or nothing.
///
/// Throws a [StateError] where git cannot list them, as outside a
/// repository.
List<String> symbolicLinksBelow(String root, String directory) {
  final staged = _listed(root, ['--stage', '--', directory]);
  final files = _listed(root, [
    '--cached',
    '--others',
    '--exclude-standard',
    '--',
    directory,
  ]);
  return {
    for (final entry in staged)
      if (entry.startsWith('$_linkMode '))
        entry.substring(entry.indexOf('\t') + 1),
    for (final file in files)
      if (FileSystemEntity.isLinkSync(fileAt(root, file))) file,
  }.toList()..sort();
}

/// The mode git gives a symbolic link.
const _linkMode = '120000';

/// The entries `git ls-files` lists with [options] in the repository at
/// [root].
List<String> _listed(String root, List<String> options) {
  final listing = Process.runSync('git', [
    'ls-files',
    '-z',
    ...options,
  ], workingDirectory: root);
  if (listing.exitCode != 0) {
    throw StateError(
      'git cannot list the files of $root: ${'${listing.stderr}'.trim()}',
    );
  }
  return [
    for (final entry in '${listing.stdout}'.split('\x00'))
      if (entry.isNotEmpty) entry,
  ];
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

/// The line ending that git's attributes keep each of [files] at in the
/// repository at [root], `lf` or `crlf`, by its path; null for a file they
/// say nothing of.
///
/// Throws a [StateError] where git cannot say.
Map<String, String?> lineEndingsOf(String root, Iterable<String> files) {
  final paths = files.toList();
  if (paths.isEmpty) return const {};
  final run = Process.runSync('git', [
    'check-attr',
    '-z',
    'eol',
    '--',
    ...paths,
  ], workingDirectory: root);
  if (run.exitCode != 0) {
    throw StateError(
      'git cannot read the attributes of $root: ${'${run.stderr}'.trim()}',
    );
  }
  final fields = '${run.stdout}'.split('\x00');
  return {
    for (
      var index = 0;
      index + _fieldsPerAttribute <= fields.length;
      index += _fieldsPerAttribute
    )
      fields[index]: switch (fields[index + 2]) {
        'unspecified' || 'unset' => null,
        final value => value,
      },
  };
}

/// The fields git gives for each attribute of a file: the path, the
/// attribute and its value.
const _fieldsPerAttribute = 3;
