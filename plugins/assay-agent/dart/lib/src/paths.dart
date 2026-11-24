/// The few operations on paths of files that the agent plugin needs, for
/// the platform it runs on. The plugin is built from source with nothing
/// but the Dart SDK, so it has these of its own.
///
/// A path is taken as the platform takes it: on Windows `\` and `/` both
/// separate its parts, a path that begins with a drive (`C:\`) or with a
/// separator is absolute, and two paths that differ only in the case of
/// their letters name the same file.
library;

import 'dart:io';

/// The directory of the project in which the agent plugin keeps what it
/// keeps, relative to the project root, with forward slashes.
const String stateDirectory = '.dart_tool/assay_agent';

/// The absolute path of [relative], a path relative to [projectRoot] with
/// forward slashes, as the platform writes it.
String projectPath(String projectRoot, String relative) =>
    [projectRoot, ...relative.split('/')].join(Platform.pathSeparator);

/// The last part of [path]: the name of the file or directory it names.
String baseName(String path) => _parts(path).lastOrNull ?? '';

/// The path of the directory that holds what [path] names.
String parentOf(String path) {
  final (:root, :parts) = _split(path);
  if (parts.isEmpty) return root.isEmpty ? '.' : root;
  final above = parts.sublist(0, parts.length - 1);
  if (above.isEmpty) return root.isEmpty ? '.' : root;
  return '$root${above.join(Platform.pathSeparator)}';
}

/// The extension of the name of the file at [path], with its dot, or an
/// empty text where the name has none.
String extensionOf(String path) {
  final name = baseName(path);
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot);
}

/// Whether [path] is absolute: on Windows one that begins with a drive or
/// a separator, and elsewhere one that begins with `/`.
bool isAbsolutePath(String path) => _split(path).root.isNotEmpty;

/// [path] as an absolute path without `.` and `..` parts, taken from the
/// working directory where it is relative.
String absoluteNormal(String path) {
  final absolute = _split(path).root.isEmpty
      ? '${Directory.current.path}${Platform.pathSeparator}$path'
      : path;
  final (:root, :parts) = _split(absolute);
  final kept = <String>[];
  for (final part in parts) {
    if (part != '..') {
      kept.add(part);
    } else if (kept.isNotEmpty) {
      kept.removeLast();
    }
  }
  return '$root${kept.join(Platform.pathSeparator)}';
}

/// [file] by its path relative to [root], with forward slashes, where it
/// is inside [root] and is not [root] itself; and `null` where it is not.
/// Both are absolute paths without `.` and `..` parts.
String? relativeWithin(String root, String file) {
  final outer = _split(root);
  final inner = _split(file);
  if (!_same(outer.root, inner.root)) return null;
  if (inner.parts.length <= outer.parts.length) return null;
  for (final (index, part) in outer.parts.indexed) {
    if (!_same(part, inner.parts[index])) return null;
  }
  return inner.parts.sublist(outer.parts.length).join('/');
}

/// Whether two parts of paths name the same: on Windows the case of their
/// letters does not count.
bool _same(String a, String b) =>
    Platform.isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;

/// The parts of [path] after its root, none of them empty or `.`.
List<String> _parts(String path) => _split(path).parts;

final _windowsRoot = RegExp(r'^(?:[a-zA-Z]:)?[\\/]{0,2}');

final _windowsSeparators = RegExp(r'[\\/]');

/// [path] cut into its root, which is empty for a relative path, and its
/// parts.
({String root, List<String> parts}) _split(String path) {
  final String root;
  final List<String> parts;
  if (Platform.isWindows) {
    root = _windowsRoot.stringMatch(path) ?? '';
    parts = path.substring(root.length).split(_windowsSeparators);
  } else {
    root = path.startsWith('/') ? '/' : '';
    parts = path.substring(root.length).split('/');
  }
  return (
    root: root.replaceAll('/', Platform.pathSeparator),
    parts: [
      for (final part in parts)
        if (part.isNotEmpty && part != '.') part,
    ],
  );
}
