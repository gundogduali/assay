import 'dart:io';

import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_file.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The snapshots that the files and the directories named for a trend
/// hold, with what the reading passed by.
@immutable
final class SnapshotsRead {
  /// Creates what a reading found: [snapshots], in the order they were
  /// read, and what it passed by.
  SnapshotsRead(Iterable<Snapshot> snapshots, {SnapshotsPassedBy? passedBy})
    : snapshots = List.unmodifiable(snapshots),
      passedBy = passedBy ?? SnapshotsPassedBy();

  /// Reads the snapshots of [paths], each a file or a directory, absolute
  /// or relative to [workingDirectory], in their order.
  ///
  /// A file is read for the records it holds: one, or one a line where its
  /// name ends with `.jsonl`. A directory gives the files directly in it
  /// whose names end with `.json` or `.jsonl`, in the order of their names,
  /// and not those of the directories below it; one of them that holds no
  /// record of a snapshot at all, such as a result of the gate, is passed
  /// by and counted, and so is one that is no regular file, which is never
  /// opened. A file named twice, by itself or in a directory, is read once.
  ///
  /// What cannot be read is passed by and kept with why, by
  /// [passedBy]: a file that cannot be read, a file named that holds no
  /// snapshot, a record of a newer version, one that lacks a field, and a
  /// line of a `.jsonl` file that is no record. The snapshots may be of
  /// more than one package, and there may be none; see [ofPackage] and
  /// [ofLatestPackage].
  ///
  /// Throws a [TrendReadingException] where a path names nothing, by
  /// [TrendReadingException.foundNone], where it names what is no regular
  /// file and no directory, and where a directory cannot be listed.
  factory SnapshotsRead.of(
    List<String> paths, {
    required String workingDirectory,
  }) {
    final reading = _Reading();
    for (final given in paths) {
      final path = p.normalize(p.join(workingDirectory, given));
      final type = FileSystemEntity.typeSync(path);
      if (type == FileSystemEntityType.directory) {
        reading.readDirectory(path, given);
      } else if (type == FileSystemEntityType.file) {
        reading.readFile(path, given, inDirectory: false);
      } else if (type == FileSystemEntityType.notFound) {
        throw TrendReadingException(
          'There is no file or directory `$given` to read snapshots from.',
          foundNone: true,
        );
      } else {
        throw TrendReadingException(
          '`$given` is no regular file and no directory, such as a named '
          'pipe or a device, so assay does not read it.',
        );
      }
    }
    return SnapshotsRead(
      reading.snapshots,
      passedBy: SnapshotsPassedBy(
        refused: reading.refused,
        filesSkipped: reading.filesSkipped,
      ),
    );
  }

  /// The snapshots, in the order they were read.
  final List<Snapshot> snapshots;

  /// What the reading passed by.
  final SnapshotsPassedBy passedBy;

  /// The trend of the snapshots.
  Trend get trend => Trend.of(snapshots, passedBy: passedBy);

  /// The snapshots of [package] alone, `null` standing for a pubspec that
  /// states no name; those of every other package are passed by and
  /// counted, by their package.
  SnapshotsRead ofPackage(String? package) {
    var passedBy = this.passedBy;
    final others = <String?, int>{};
    for (final snapshot in snapshots) {
      final theirs = snapshot.place.package;
      if (theirs != package) others[theirs] = (others[theirs] ?? 0) + 1;
    }
    for (final MapEntry(key: other, value: count) in others.entries) {
      passedBy = passedBy.withOtherPackage(other, count);
    }
    return SnapshotsRead([
      for (final snapshot in snapshots)
        if (snapshot.place.package == package) snapshot,
    ], passedBy: passedBy);
  }

  /// The snapshots of the package of the latest of them, by the moment it
  /// was taken, and of two at one moment the one read later; those of
  /// every other package are passed by and counted. A package that was
  /// renamed is another package: the trend follows the name it has now.
  SnapshotsRead get ofLatestPackage {
    Snapshot? latest;
    for (final snapshot in snapshots) {
      if (latest == null || !snapshot.place.at.isBefore(latest.place.at)) {
        latest = snapshot;
      }
    }
    return latest == null ? this : ofPackage(latest.place.package);
  }

  /// What a reading of [paths] that found no snapshot to show says: the
  /// one reason where one record or file named was refused and nothing
  /// else passed by, else that none was found, with what was passed by
  /// and why.
  String noneFoundIn(List<String> paths) {
    if (passedBy case SnapshotsPassedBy(
      refused: [final only],
      filesSkipped: 0,
      otherPackages: Map(isEmpty: true),
    )) {
      return only.message;
    }
    final phrases = passedBy.phrases(code: (text) => '`$text`');
    return [
      'assay found no snapshot in '
          '${paths.map((path) => '`$path`').join(', ')}.',
      if (phrases.isNotEmpty)
        'It passed by ${SnapshotsPassedBy.joined(phrases)}.',
      for (final refusal in passedBy.unread) refusal.message,
      'A directory gives the files directly in it whose names end with '
          '.json or .jsonl.',
    ].join(' ');
  }
}

/// The snapshots of the paths read so far, and what was passed by.
final class _Reading {
  final snapshots = <Snapshot>[];
  final refused = <SnapshotFileException>[];
  int filesSkipped = 0;

  /// The files read so far, each by the path behind every link to it.
  final _read = <String>{};

  /// Reads the files directly in the directory [path], named [given].
  void readDirectory(String path, String given) {
    final List<FileSystemEntity> entries;
    try {
      entries = Directory(path).listSync();
    } on FileSystemException catch (exception) {
      throw TrendReadingException(
        'assay could not read the directory `$given`: '
        '${fileErrorText(exception)}.',
      );
    }
    final files = [
      for (final entry in entries)
        if (_snapshotExtensions.contains(p.extension(entry.path))) entry.path,
    ]..sort();
    for (final file in files) {
      final type = FileSystemEntity.typeSync(file);
      if (type == FileSystemEntityType.file) {
        readFile(file, p.join(given, p.basename(file)), inDirectory: true);
      } else if (type != FileSystemEntityType.directory) {
        // A named pipe, a device or a link that leads nowhere.
        filesSkipped++;
      }
    }
  }

  /// Reads the file [path], named [given], by itself or as one that a
  /// directory gave, which is passed by and counted where it holds no
  /// snapshot at all. What else cannot be read is kept with why.
  void readFile(String path, String given, {required bool inDirectory}) {
    if (!_read.add(_placeOf(path))) return;
    try {
      final read = SnapshotFile(path, shownAs: given).read();
      snapshots.addAll(read.snapshots);
      refused.addAll(read.refused);
    } on SnapshotFileException catch (exception) {
      if (inDirectory && exception.holdsNoSnapshot) {
        filesSkipped++;
      } else {
        refused.add(exception);
      }
    }
  }

  /// Where the file [path] is, by the path behind every link to it, or by
  /// [path] itself where that cannot be told.
  static String _placeOf(String path) {
    try {
      return File(path).resolveSymbolicLinksSync();
    } on FileSystemException {
      return path;
    }
  }

  /// The endings of the names of the files a directory gives.
  static const _snapshotExtensions = {'.json', '.jsonl'};
}

/// A path named for a trend cannot be read: it names nothing, what is no
/// regular file and no directory, or a directory that cannot be listed.
@immutable
final class TrendReadingException implements Exception {
  /// Creates the exception that [message] describes, of a path that names
  /// nothing where [foundNone] says so.
  const TrendReadingException(this.message, {this.foundNone = false});

  /// What cannot be read and why.
  final String message;

  /// Whether the path names nothing, as a store of snapshots that does not
  /// exist yet.
  final bool foundNone;

  @override
  String toString() => message;
}
