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
  /// holds none; and apart from them each record it holds that this version
  /// of assay does not read, with why: one of a newer version, one that
  /// lacks a field or holds one in another form, and a line of a `.jsonl`
  /// file that is no record of a snapshot at all, beside lines that are.
  ///
  /// Throws a [SnapshotFileException] when the file cannot be read, and
  /// when it holds no record of a snapshot at all, by
  /// [SnapshotFileException.holdsNoSnapshot]: it is not text in UTF-8, or
  /// its record, or each line of a `.jsonl` file, is not JSON, no JSON
  /// object, or names no schema of a snapshot.
  SnapshotsInFile read() {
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
    final records = _recordsOf(text);
    final refused = [for (final (_, failure) in records) ?failure];
    if (records.isNotEmpty &&
        refused.length == records.length &&
        refused.every((failure) => failure.holdsNoSnapshot)) {
      throw refused.first;
    }
    return SnapshotsInFile([
      for (final (snapshot, _) in records) ?snapshot,
    ], refused: refused);
  }

  /// The records [text], the text of the file, holds: the whole text, or
  /// each line that is not empty in a file whose name ends with `.jsonl`;
  /// each the snapshot it holds, or why it holds none that this version
  /// reads.
  List<(Snapshot?, SnapshotFileException?)> _recordsOf(String text) =>
      _holdsLines
      ? [
          for (final (index, line)
              in const LineSplitter().convert(text).indexed)
            if (line.trim().isNotEmpty) _recordOf(line, place: index + 1),
        ]
      : [_recordOf(text, place: null)];

  /// The snapshot [text] holds, the whole file or its line [place], or why
  /// it holds none that this version reads.
  (Snapshot?, SnapshotFileException?) _recordOf(
    String text, {
    required int? place,
  }) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return (
        null,
        _refused('it is not JSON', line: place, namesNoSnapshot: true),
      );
    }
    try {
      return (snapshotOfJson(json), null);
    } on SnapshotFormatException catch (exception) {
      return (
        null,
        _refused(
          exception.why,
          line: place,
          namesNoSnapshot: exception.namesNoSnapshot,
          newerSchema: exception.newerSchema,
        ),
      );
    }
  }

  SnapshotFileException _refused(
    String why, {
    required bool namesNoSnapshot,
    int? line,
    String? newerSchema,
  }) => SnapshotFileException(
    '${line == null ? 'The file' : 'Line $line of the file'} `$_named` '
    'holds no snapshot that this version of assay reads: $why.',
    holdsNoSnapshot: namesNoSnapshot,
    newerSchema: newerSchema,
  );
}

/// What a file of snapshots holds: the snapshots that this version of
/// assay reads, and each record that it does not read, with why.
@immutable
final class SnapshotsInFile {
  /// Creates what a file holds: [snapshots] and [refused], each in the
  /// order the file holds them.
  SnapshotsInFile(
    Iterable<Snapshot> snapshots, {
    Iterable<SnapshotFileException> refused = const [],
  }) : snapshots = List.unmodifiable(snapshots),
       refused = List.unmodifiable(refused);

  /// The snapshots that this version reads.
  final List<Snapshot> snapshots;

  /// Why each record that this version does not read is not read, naming
  /// the file and, in a `.jsonl` file, the line.
  final List<SnapshotFileException> refused;
}

/// A file of snapshots cannot be read, or holds what is no snapshot.
@immutable
final class SnapshotFileException implements Exception {
  /// Creates the exception that [message] describes; [holdsNoSnapshot]
  /// says whether the file holds no record of a snapshot at all, and
  /// [newerSchema] names the newer version of the record that a record it
  /// holds is of, if it is.
  const SnapshotFileException(
    this.message, {
    this.holdsNoSnapshot = false,
    this.newerSchema,
  });

  /// What cannot be read, where it is and why.
  final String message;

  /// The schema of the newer version of the record that the record refused
  /// is of, such as `assay.snapshot/2`, or `null` where it is of none.
  final String? newerSchema;

  /// Whether the file, or the record or line refused, holds no record of a
  /// snapshot of any version: it is not text in UTF-8, not JSON, no JSON
  /// object, or names no schema of a snapshot. A file that cannot be read,
  /// a record of a newer version and one that lacks a field are records of
  /// snapshots all the same, which cannot be read.
  final bool holdsNoSnapshot;

  @override
  String toString() => message;
}
