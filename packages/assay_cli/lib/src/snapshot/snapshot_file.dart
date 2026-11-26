import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/printable.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_json.dart';
import 'package:assay_cli/src/snapshot/snapshot_reading.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// A file of snapshots: one that `--snapshot` writes a record to, or one
/// that is read for the records it holds.
///
/// A record is one line of JSON with a line feed after it. A file whose
/// name ends with `.jsonl` holds a record a line; any other holds one.
@immutable
final class SnapshotFile {
  /// The file at [path], an absolute path, which a message names as
  /// [shownAs], as it was given, where it is given.
  const SnapshotFile(this.path, {String? shownAs}) : _shownAs = shownAs;

  /// The file that `--snapshot` given [target], an absolute path, writes
  /// [snapshot] to: [target] itself, unless it is a directory, one there is
  /// or a path that ends with a separator. Then it is a file in that
  /// directory named by the moment of the run, the commit and the command,
  /// such as `20261126T100000Z-3f1c2ab4d5e6-gate.json`, so that the names
  /// sort by time; one of a run at no commit names `no-commit`.
  factory SnapshotFile.at(String target, Snapshot snapshot) {
    final isDirectory =
        target.endsWith('/') ||
        target.endsWith(p.separator) ||
        FileSystemEntity.isDirectorySync(target);
    return SnapshotFile(
      isDirectory ? p.join(target, nameOf(snapshot)) : target,
    );
  }

  /// The name of the file of [snapshot] in a directory of snapshots.
  static String nameOf(Snapshot snapshot) {
    final at = timeText(snapshot.place.at).replaceAll(RegExp('[-:]'), '');
    final commit = switch (snapshot.place.commit?.id) {
      final id? when id.length > _commitLength => id.substring(
        0,
        _commitLength,
      ),
      final id? => id,
      null => 'no-commit',
    };
    return '$at-$commit-${snapshot.command}.json';
  }

  /// How many characters of the name of the commit the name of a file
  /// keeps.
  static const _commitLength = 12;

  /// Where the file is.
  final String path;

  /// How a message names the file, or `null` where it names it by [path].
  final String? _shownAs;

  /// How a message names the file.
  String get _named => _shownAs ?? path;

  /// Whether the file holds a record a line.
  bool get _holdsLines => p.extension(path) == '.jsonl';

  /// Writes [snapshot] to the file, in place of what it held, and creates
  /// the directories it is in. The text is whole, in a file of its own
  /// beside it, before it takes the place of what the file held, and that
  /// file is removed again when it cannot.
  ///
  /// Throws a [FileSystemException] when the file cannot be written; what
  /// it held is then as it was.
  void write(Snapshot snapshot) {
    final text = jsonWithEscapes(jsonEncode(snapshotJson(snapshot)));
    final written = File('$path.$pid.new');
    try {
      File(path).parent.createSync(recursive: true);
      written
        ..writeAsStringSync('$text\n', flush: true)
        ..renameSync(path);
    } on FileSystemException {
      // The write can have failed before there was such a file.
      if (written.existsSync()) written.deleteSync();
      rethrow;
    }
  }

  /// The snapshots the file holds, in the order it holds them: one, or one
  /// a line in a file whose name ends with `.jsonl`, where an empty line
  /// holds none.
  ///
  /// Throws a [SnapshotFileException] when the file cannot be read, and
  /// when it holds anything that is no record of `assay.snapshot/1`.
  List<Snapshot> read() {
    final List<int> bytes;
    try {
      bytes = File(path).readAsBytesSync();
    } on FileSystemException catch (exception) {
      throw SnapshotFileException(
        'assay could not read the snapshot `$_named`: '
        '${fileErrorText(exception)}.',
      );
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw _refused('it is not text in UTF-8', namesNoSnapshot: true);
    }
    if (!_holdsLines) return [_recordOf(text, place: null, first: true)];
    final records = <Snapshot>[];
    for (final (index, line) in const LineSplitter().convert(text).indexed) {
      if (line.trim().isEmpty) continue;
      records.add(_recordOf(line, place: index + 1, first: records.isEmpty));
    }
    return records;
  }

  /// The snapshot [text] holds, the whole file or its line [place], which
  /// is its [first] record or a later one.
  Snapshot _recordOf(String text, {required int? place, required bool first}) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw _refused('it is not JSON', line: place, namesNoSnapshot: first);
    }
    try {
      return snapshotOfJson(json);
    } on SnapshotFormatException catch (exception) {
      throw _refused(
        exception.why,
        line: place,
        namesNoSnapshot: first && exception.namesNoSnapshot,
      );
    }
  }

  SnapshotFileException _refused(
    String why, {
    required bool namesNoSnapshot,
    int? line,
  }) => SnapshotFileException(
    '${line == null ? 'The file' : 'Line $line of the file'} `$_named` '
    'holds no snapshot that this version of assay reads: $why.',
    holdsNoSnapshot: namesNoSnapshot,
  );
}

/// A file of snapshots cannot be read, or holds what is no snapshot.
@immutable
final class SnapshotFileException implements Exception {
  /// Creates the exception that [message] describes; [holdsNoSnapshot]
  /// says whether the file holds no record of a snapshot at all.
  const SnapshotFileException(this.message, {this.holdsNoSnapshot = false});

  /// What cannot be read, where it is and why.
  final String message;

  /// Whether the file holds no record of a snapshot of any version: its
  /// first record is not text in UTF-8, not JSON, no JSON object, or names
  /// no schema of a snapshot. A file that cannot be read, one of a newer
  /// version of the record and one with a record that lacks a field, or a
  /// later line that is no record, are files of snapshots all the same,
  /// which cannot be read.
  final bool holdsNoSnapshot;

  @override
  String toString() => message;
}
