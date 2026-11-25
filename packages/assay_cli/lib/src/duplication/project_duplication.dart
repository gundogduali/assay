import 'dart:collection';

import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:assay_cli/src/duplication/duplicated_regions.dart';
import 'package:meta/meta.dart';

/// The duplicated code of a set of files: of each file its code lines,
/// its duplicated lines and its regions, and their sums.
@immutable
final class ProjectDuplication {
  ProjectDuplication._({
    required this.settings,
    required this.files,
    required this.blocks,
  }) : total = DuplicationCount.sum([
         for (final file in files.values) file.count,
       ]);

  /// Detects the duplicated code of the files [byFile], the tokens of each
  /// by its path, under [settings].
  ///
  /// The files are taken in the order of their paths, so that what is
  /// found does not depend on the order of the map.
  factory ProjectDuplication.of(
    Map<String, CodeTokens> byFile,
    CloneSettings settings,
  ) {
    final files = byFile.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final paths = [for (final file in files) file.key];
    final tokens = [for (final file in files) file.value];
    final blocks = duplicatedBlocksIn(tokens, settings);
    final regions = duplicatedRegionsIn(tokens, blocks, paths: paths);
    return ProjectDuplication._(
      settings: settings,
      files: {
        for (final (index, path) in paths.indexed)
          path: FileDuplication(
            codeLineNumbers: tokens[index].codeLines,
            duplicatedLines: {
              for (final region in regions[index]) ...region.codeLines,
            },
            regions: regions[index],
          ),
      },
      blocks: blocks,
    );
  }

  /// The thresholds the code was found duplicated by.
  final CloneSettings settings;

  /// The duplication of each file, by its path, in the order of the paths.
  final Map<String, FileDuplication> files;

  /// The duplicated blocks; the file of a copy is the index of its path
  /// among the paths of [files], in their order.
  final List<DuplicatedBlock> blocks;

  /// The code lines of all files, and how many of them are duplicated.
  final DuplicationCount total;
}

/// The duplicated code of one file.
@immutable
final class FileDuplication {
  /// Creates the duplication of a file whose code lines are
  /// [codeLineNumbers], of which [duplicatedLines] are in its [regions].
  FileDuplication({
    required List<int> codeLineNumbers,
    required Set<int> duplicatedLines,
    required List<DuplicatedRegion> regions,
  }) : codeLineNumbers = UnmodifiableListView(codeLineNumbers),
       duplicatedLines = Set.unmodifiable(duplicatedLines),
       regions = List.unmodifiable(regions);

  /// The code lines of the file, each by its number counted from one, in
  /// order: those the gate counts among the new lines of a change.
  final List<int> codeLineNumbers;

  /// The number of code lines of the file.
  int get codeLines => codeLineNumbers.length;

  /// The code lines that lie in a duplicated region, each by its number
  /// counted from one.
  final Set<int> duplicatedLines;

  /// The duplicated regions of the file, in the order of their first
  /// tokens.
  final List<DuplicatedRegion> regions;

  /// The number of code lines and of duplicated ones.
  DuplicationCount get count => DuplicationCount(
    codeLines: codeLines,
    duplicatedLines: duplicatedLines.length,
  );
}

/// A number of code lines and how many of them are duplicated.
@immutable
final class DuplicationCount {
  /// Creates the count of [duplicatedLines] lines out of [codeLines] ones.
  const DuplicationCount({
    required this.codeLines,
    required this.duplicatedLines,
  });

  /// The sum of [counts].
  factory DuplicationCount.sum(Iterable<DuplicationCount> counts) =>
      DuplicationCount(
        codeLines: counts.fold(0, (sum, count) => sum + count.codeLines),
        duplicatedLines: counts.fold(
          0,
          (sum, count) => sum + count.duplicatedLines,
        ),
      );

  /// The number of code lines.
  final int codeLines;

  /// The number of code lines that are duplicated.
  final int duplicatedLines;

  /// The share of the code lines that are duplicated, in percent rounded
  /// up to one decimal; `null` when there is no code line.
  ///
  /// It is for showing: a decision compares the two numbers themselves.
  /// Rounded up, a share never shows a ceiling of at most one decimal met
  /// that it goes over: 101 of 2000 lines are 5.1%, 1 of 2000 is 0.1%, and
  /// only no duplicated line is 0.0%.
  double? get percent => codeLines == 0
      ? null
      : ((duplicatedLines * _whole * _tenths + codeLines - 1) ~/ codeLines) /
            _tenths;

  /// A whole in percent.
  static const _whole = 100;

  /// The parts of a percent that [percent] is rounded up to: tenths.
  static const _tenths = 10;

  @override
  bool operator ==(Object other) =>
      other is DuplicationCount &&
      other.codeLines == codeLines &&
      other.duplicatedLines == duplicatedLines;

  @override
  int get hashCode => Object.hash(codeLines, duplicatedLines);

  @override
  String toString() => '$duplicatedLines of $codeLines';
}
