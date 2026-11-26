import 'package:assay_cli/src/snapshot/snapshot_file.dart';
import 'package:meta/meta.dart';

/// What a reading of snapshots passed by, and why: the records of other
/// packages than the one read, the records that this version of assay
/// does not read, each with why and where it is, and the files of a
/// directory that hold no snapshot at all.
///
/// A store of snapshots is kept by CI from one run to the next and is
/// never judged: a record that cannot be read there, of a newer version,
/// or of a package that was renamed, is passed by and counted, so that
/// what it holds besides is still read.
@immutable
final class SnapshotsPassedBy {
  /// Creates what a reading passed by: [refused], the records and the
  /// files named that this version does not read, in the order they were
  /// read; [filesSkipped] files of a directory that hold no snapshot; and
  /// [otherPackages], how many records of each other package.
  SnapshotsPassedBy({
    Iterable<SnapshotFileException> refused = const [],
    this.filesSkipped = 0,
    Map<String?, int> otherPackages = const {},
  }) : refused = List.unmodifiable(refused),
       otherPackages = Map.unmodifiable(otherPackages);

  /// Why each record, or file named, that this version does not read is
  /// not read, naming its file and, in a `.jsonl` file, its line.
  final List<SnapshotFileException> refused;

  /// How many files a directory gave that hold no snapshot at all.
  final int filesSkipped;

  /// How many records of each package other than the one read were passed
  /// by, by the name of the package, `null` for a pubspec that states none.
  final Map<String?, int> otherPackages;

  /// How many records were passed by: those of other packages and those
  /// refused.
  int get records =>
      otherPackages.values.fold(refused.length, (sum, count) => sum + count);

  /// Whether nothing was passed by.
  bool get isEmpty => records == 0 && filesSkipped == 0;

  /// What is passed by, with [records] more of [package] among the other
  /// packages.
  SnapshotsPassedBy withOtherPackage(String? package, int records) =>
      SnapshotsPassedBy(
        refused: refused,
        filesSkipped: filesSkipped,
        otherPackages: {
          ...otherPackages,
          package: (otherPackages[package] ?? 0) + records,
        },
      );

  /// The records refused that are of a newer version of the record.
  List<SnapshotFileException> get newer => [
    for (final refusal in refused)
      if (refusal.newerSchema != null) refusal,
  ];

  /// The records refused that are of no newer version: what cannot be read
  /// or holds no record that this version reads, each naming its place.
  List<SnapshotFileException> get unread => [
    for (final refusal in refused)
      if (refusal.newerSchema == null) refusal,
  ];

  /// What was passed by, one phrase for each kind, in this order: the
  /// records of each other package, by the name of the package; those of a
  /// newer version, with the versions; where [counted] says so, those that
  /// this version does not read and the files that hold no snapshot. Each
  /// name is written as [code] writes it. None where nothing was passed by.
  List<String> phrases({
    required String Function(String text) code,
    bool counted = true,
  }) {
    final newer = this.newer;
    final unread = this.unread;
    return [
      ..._ofOtherPackages(code),
      if (newer.isNotEmpty)
        '${_count(newer.length, 'snapshot')} of a newer version '
            '(${{for (final one in newer) ?one.newerSchema}.map(code).join(', ')}), '
            'which a later version of assay reads',
      if (counted && unread.isNotEmpty)
        '${_count(unread.length, 'record')} that this version of assay does '
            'not read',
      if (counted && filesSkipped > 0)
        '${_count(filesSkipped, 'file')} that '
            '${filesSkipped == 1 ? 'holds' : 'hold'} none',
    ];
  }

  /// The phrase of the records of each other package, by the name of the
  /// package, each name written as [code] writes it.
  List<String> _ofOtherPackages(String Function(String text) code) => [
    for (final package in otherPackages.keys.toList()..sort(_byName))
      '${_count(otherPackages[package] ?? 0, 'snapshot')} of '
          '${package == null ? 'a package whose pubspec states no name' : 'the package ${code(package)}'}',
  ];

  /// [phrases] as one clause: `a`, `a and b`, `a, b and c`.
  static String joined(List<String> phrases) => switch (phrases) {
    [] => '',
    [final only] => only,
    [...final most, final last] => '${most.join(', ')} and $last',
  };

  static String _count(int count, String noun) =>
      count == 1 ? '1 $noun' : '$count ${noun}s';

  /// The order of two names of packages: by the name, a package that
  /// states none last.
  static int _byName(String? a, String? b) => switch ((a, b)) {
    (final a?, final b?) => a.compareTo(b),
    (null, null) => 0,
    (null, _) => 1,
    (_, null) => -1,
  };
}
