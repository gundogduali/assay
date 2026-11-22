import 'dart:io';

import 'package:path/path.dart' as p;

/// The names the file system holds the files of a project under.
///
/// A source of changed files can spell the path of a file otherwise than
/// the file system does, where the file system takes two spellings for one
/// name. Git names a file as its index does, so in the case of the letters
/// it was added with, and it can name in composed characters a file whose
/// name the file system holds decomposed. The files assay's engine judges
/// are named as the file system lists them. This class finds, for a path
/// as a source spells it, the path the file system lists.
///
/// It asks the file system itself which entry of a directory a name stands
/// for, so it knows nothing of the rules by which a file system takes two
/// names for one. The directories it lists are kept for as long as it
/// lives: it is made for one judgement.
final class PathsOnDisk {
  /// Creates the names of the files below the directory [root].
  PathsOnDisk(this._root);

  final String _root;

  /// By its path, the names of the entries of each directory listed so
  /// far, and `null` for one that cannot be listed.
  final Map<String, Set<String>?> _listed = {};

  /// [path], a path relative to the root with forward slashes, as the file
  /// system lists it; or `null` when the file system lists nothing that
  /// [path] names, which is also so below a directory that cannot be
  /// listed.
  String? of(String path) {
    var directory = _root;
    final listed = <String>[];
    for (final name in p.posix.split(path)) {
      final entry = _entryNamed(name, directory);
      if (entry == null) return null;
      listed.add(entry);
      directory = p.join(directory, entry);
    }
    return p.posix.joinAll(listed);
  }

  /// The name under which [directory] lists what [name] stands for in it,
  /// or `null` when it lists no such entry.
  String? _entryNamed(String name, String directory) {
    final names = _listed.putIfAbsent(directory, () => _namesIn(directory));
    if (names == null) return null;
    if (names.contains(name)) return name;
    final asked = p.join(directory, name);
    if (FileSystemEntity.typeSync(asked, followLinks: false) ==
        FileSystemEntityType.notFound) {
      return null;
    }
    for (final candidate in names) {
      try {
        if (FileSystemEntity.identicalSync(
          p.join(directory, candidate),
          asked,
        )) {
          return candidate;
        }
      } on FileSystemException {
        // An entry that is gone by now is not the one.
        continue;
      }
    }
    return null;
  }

  static Set<String>? _namesIn(String directory) {
    try {
      return {
        for (final entry in Directory(directory).listSync(followLinks: false))
          p.basename(entry.path),
      };
    } on FileSystemException {
      return null;
    }
  }
}
