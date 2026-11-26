import 'dart:io';

import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_file.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The snapshots that the files and the directories named for a trend
/// hold, with the number of files a directory gave that hold none.
@immutable
final class SnapshotsRead {
  /// Creates what a reading found: [snapshots], in the order they were
  /// read, and [filesSkipped] files that hold no snapshot.
  SnapshotsRead(Iterable<Snapshot> snapshots, {required this.filesSkipped})
    : snapshots = List.unmodifiable(snapshots);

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
  /// Throws a [TrendReadingException] where a path names nothing, or what
  /// is no regular file and no directory; where a file named, or a file a
  /// directory gives that holds snapshots, cannot be read or holds what is
  /// no record that this version reads, a newer version among them; where
  /// no snapshot is found; and where the snapshots are of more than one
  /// package. Where a path names nothing or no snapshot is found, it says
  /// so by [TrendReadingException.foundNone].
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
    final read = SnapshotsRead(
      reading.snapshots,
      filesSkipped: reading.filesSkipped,
    );
    if (read.snapshots.isEmpty) throw _noneFound(paths, read.filesSkipped);
    read._checkOnePackage();
    return read;
  }

  /// The snapshots, in the order they were read.
  final List<Snapshot> snapshots;

  /// How many files a directory gave that hold no snapshot.
  final int filesSkipped;

  /// The trend of the snapshots.
  Trend get trend => Trend.of(snapshots, filesSkipped: filesSkipped);

  /// Refuses snapshots of more than one package, naming them.
  void _checkOnePackage() {
    final packages = {for (final snapshot in snapshots) snapshot.place.package};
    if (packages.length < 2) return;
    final named = [
      for (final package in packages)
        if (package == null) 'one that names none' else '`$package`',
    ];
    throw TrendReadingException(
      'The snapshots are of ${packages.length} packages, '
      '${named.take(named.length - 1).join(', ')} and ${named.last}, and a '
      'trend is of one: name the snapshots of one package. A package whose '
      'pubspec changed its name is another package.',
    );
  }
}

/// What a reading says where it found no snapshot in [paths], and passed
/// by [skipped] files that hold none.
TrendReadingException _noneFound(List<String> paths, int skipped) {
  final passedBy = switch (skipped) {
    0 => '',
    1 => ' It passed by 1 file that holds none.',
    _ => ' It passed by $skipped files that hold none.',
  };
  return TrendReadingException(
    'assay found no snapshot in ${paths.map((path) => '`$path`').join(', ')}.'
    '$passedBy A directory gives the files directly in it whose names end '
    'with .json or .jsonl.',
    foundNone: true,
  );
}

/// The snapshots of the paths read so far.
final class _Reading {
  final snapshots = <Snapshot>[];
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
  /// directory gave, which is passed by where it holds no snapshot.
  void readFile(String path, String given, {required bool inDirectory}) {
    if (!_read.add(_placeOf(path))) return;
    try {
      snapshots.addAll(SnapshotFile(path, shownAs: given).read());
    } on SnapshotFileException catch (exception) {
      if (inDirectory && exception.holdsNoSnapshot) {
        filesSkipped++;
        return;
      }
      throw TrendReadingException(exception.message);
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

/// The snapshots named for a trend cannot be read, or are not of one
/// package.
@immutable
final class TrendReadingException implements Exception {
  /// Creates the exception that [message] describes, of a reading that
  /// found no snapshot where [foundNone] says so.
  const TrendReadingException(this.message, {this.foundNone = false});

  /// What cannot be read and why, or what is wrong with what was read.
  final String message;

  /// Whether the reading found no snapshot and nothing it refused: a path
  /// named that names nothing, or files and directories that hold no
  /// snapshot, of which a directory may give files that it passes by.
  final bool foundNone;

  @override
  String toString() => message;
}
