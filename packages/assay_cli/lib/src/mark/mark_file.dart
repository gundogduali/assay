import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/mark/mark_entries.dart';
import 'package:assay_cli/src/mark/project_mark.dart';
import 'package:assay_cli/src/version.dart';
import 'package:meta/meta.dart';

/// The file of a mark of a project, which `assay mark` writes and a later
/// judgement of what changed since reads.
///
/// Its format belongs to assay's command-line program and is opaque to
/// whatever calls the program: such a caller keeps the file and hands its
/// path back, and reads nothing in it. The format is versioned by
/// [schema]; a file of another version is not read, and the mark is taken
/// again. It is one JSON object with the name of the format, its version,
/// the version of assay that wrote it, when the mark was taken, whether
/// the project was in a repository, and the parts of the mark under
/// `parts`, each as an entry by its name.
@immutable
final class MarkFile {
  /// The file at [path], an absolute path.
  const MarkFile(this.path);

  /// The name of the format, which the file holds under `format`.
  static const format = 'assay-mark';

  /// The version of the format, which the file holds under `schema`. It is
  /// raised with every change of what a part of the file holds or how it
  /// is written. A part added beside the others keeps it: an earlier
  /// release passes the part by, and a mark without it holds none of it.
  static const schema = 2;

  /// Where the file is.
  final String path;

  /// Writes [mark], taken at [takenAt], to the file, and creates the
  /// directories it is in. The text is whole, in a file of its own beside
  /// it, before it takes the place of what the file held, and that file is
  /// removed again when it cannot.
  ///
  /// Throws a [FileSystemException] when the file cannot be written; what
  /// it held is then as it was.
  void write(ProjectMark mark, {required DateTime takenAt}) {
    final parts = mark.storedIn(_Parts(path, const {}));
    final text = const JsonEncoder.withIndent('  ').convert({
      'format': format,
      'schema': schema,
      'assay': assayVersion,
      'takenAt': takenAt.toUtc().toIso8601String(),
      'repository': mark.base != null,
      'parts': parts._entries,
    });
    final file = File(path);
    final written = File('$path.$pid.new');
    try {
      file.parent.createSync(recursive: true);
      written
        ..writeAsStringSync('$text\n', flush: true)
        ..renameSync(path);
    } on FileSystemException {
      // The write can have failed before there was such a file.
      if (written.existsSync()) written.deleteSync();
      rethrow;
    }
  }

  /// The mark the file holds, and when it was taken.
  ///
  /// Throws a [MarkFileException] when there is no such file, when it
  /// cannot be read, and when it holds no mark of this version of the
  /// format.
  ({ProjectMark mark, DateTime takenAt}) read() {
    final Object? json;
    try {
      json = jsonDecode(File(path).readAsStringSync());
    } on FileSystemException catch (exception) {
      throw MarkFileException(
        'assay could not read the mark at `$path`: '
        '${fileErrorText(exception)}.',
      );
    } on FormatException {
      throw _noMark('it is not JSON');
    }
    if (json case {
      'format': MarkFile.format,
      'schema': final Object? version,
      'takenAt': final String at,
      'parts': final Map<String, Object?> parts,
    }) {
      if (version != schema) {
        throw _noMark('it is of version $version of the format, not $schema');
      }
      final takenAt = DateTime.tryParse(at);
      final mark = ProjectMark.of(_Parts(path, parts));
      if (takenAt != null && mark != null) {
        return (mark: mark, takenAt: takenAt.toUtc());
      }
    }
    throw _noMark('it is no mark of a project');
  }

  MarkFileException _noMark(String why) => MarkFileException(
    'The file `$path` holds no mark that this version of assay reads: '
    '$why. Take the mark again with `assay mark`.',
  );
}

/// A mark file cannot be read.
@immutable
final class MarkFileException implements Exception {
  /// Creates the exception that [message] describes.
  const MarkFileException(this.message);

  /// What cannot be read, where it is and what to do about it.
  final String message;

  @override
  String toString() => message;
}

/// The parts of a mark as the mark file at [_path] holds them.
final class _Parts implements MarkEntries<_Parts> {
  _Parts(this._path, Map<String, Object?> entries)
    : _entries = Map.unmodifiable(entries);

  final String _path;

  final Map<String, Object?> _entries;

  @override
  Object? operator [](String entry) => _entries[entry];

  @override
  _Parts withEntry(String entry, Object? value) =>
      _Parts(_path, {..._entries, entry: value});

  @override
  MarkFileException notA(String entry, String part) => MarkFileException(
    'The part `$entry` of the mark at `$_path` is not $part. Take the mark '
    'again with `assay mark`.',
  );
}
