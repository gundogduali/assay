import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:meta/meta.dart';

/// The duplicated code that a report shows: of the files it names among
/// those the detection read, each with its code lines, its duplicated lines
/// and its regions as found over all of them, and their sums.
///
/// A copy in a file the report does not name counts all the same: a region
/// of a file it names may copy code anywhere the detection read. So the
/// share of the files named is that of their own lines, with copies of
/// their code elsewhere counted.
@immutable
final class ReportedDuplication {
  /// Creates the duplication of [files], each by the path a report names it
  /// by, in their order, found under [settings] in [blocks] blocks.
  ReportedDuplication({
    required this.settings,
    required Map<String, FileDuplication> files,
    required this.blocks,
  }) : files = Map.unmodifiable(files),
       total = DuplicationCount.sum([
         for (final file in files.values) file.count,
       ]);

  /// What [found] shows of the files the report names: the file of
  /// [found] at a path is named by what [shownAs] gives for that path, and
  /// is not named where that is `null`. The files are in the order of the
  /// paths they are named by.
  factory ReportedDuplication.of(
    ProjectDuplication found, {
    required String? Function(String path) shownAs,
  }) {
    final entries = found.files.entries.toList();
    final shown = [for (final entry in entries) shownAs(entry.key)];
    final files = [
      for (final (index, entry) in entries.indexed)
        if (shown[index] case final name?) MapEntry(name, entry.value),
    ]..sort((a, b) => a.key.compareTo(b.key));
    return ReportedDuplication(
      settings: found.settings,
      files: Map.fromEntries(files),
      blocks: found.blocks
          .where(
            (block) => block.copies.any((copy) => shown[copy.file] != null),
          )
          .length,
    );
  }

  /// The thresholds the code was found duplicated by.
  final CloneSettings settings;

  /// The duplication of each file named, by the path it is named by, in
  /// the order of the paths.
  final Map<String, FileDuplication> files;

  /// The number of duplicated blocks that have a copy in a file named.
  final int blocks;

  /// The code lines of the files named, and how many of them are
  /// duplicated.
  final DuplicationCount total;

  /// The number of duplicated regions of the files named.
  int get regions =>
      files.values.fold(0, (sum, file) => sum + file.regions.length);
}
