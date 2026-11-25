import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/duplication/duplicated_regions.dart';
import 'package:assay_cli/src/reporters/console_rows.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// `duplicated_code`: a region of the shipped code of the project that
/// copies of a block of code found elsewhere in it cover.
///
/// The code is the code that the detection of duplicated code reads: the
/// Dart files under `lib/` of each package that assay judges, outside the
/// check's own `exclude`, each judged and not generated. A file outside it
/// is neither reported nor makes a copy of its code reported elsewhere.
///
/// Each duplicated region of a file is one result, at the region: from the
/// first token of its first copy to the last token of the copy that ends
/// last. Its message names the other places of its code, three of them by
/// their files and lines and the rest by their number, and they are its
/// related places too. So a region that stood keeps its place, and its
/// identity, when a copy of its code is added elsewhere.
final class DuplicatedCode implements CrossFileAnalysis {
  /// Creates the check.
  const DuplicatedCode();

  /// How to fix a result of the check.
  static const howToFix =
      'Move the shared code into one function, widget or class, and use it '
      'from each place.';

  /// How many of the other places of its code a message names by their
  /// files and lines.
  static const _named = 3;

  @override
  CrossFileCheck get check => CrossFileCheck.duplicatedCode;

  @override
  List<CrossFileFinding> findingsIn(ProjectFacts project) {
    final relativePath = project.packages.project.relativePath;
    return [
      for (final MapEntry(key: path, value: file)
          in project.duplication.files.entries)
        for (final region in file.regions)
          _findingOf(path, region, relativePath),
    ];
  }

  /// The result of [region] of the file at the absolute [path], whose
  /// places are named by the paths that [relativePath] makes of theirs.
  static CrossFileFinding _findingOf(
    String path,
    DuplicatedRegion region,
    String Function(String path) relativePath,
  ) {
    final places = [
      for (final place in region.places)
        (
          place,
          RelatedPlace(file: relativePath(place.path), range: place.range),
        ),
    ]..sort((a, b) => _compare(a.$2, b.$2));
    return CrossFileFinding(
      path: path,
      range: region.range,
      message: messageOf(region, [for (final (_, named) in places) named]),
      howToFix: howToFix,
      related: [for (final (place, _) in places) place],
    );
  }

  /// What a result of the check says of [region], whose other places are
  /// [places], in the order of their files and lines: as `This block of 29
  /// lines is duplicated at lib/b.dart:4-32, lib/c.dart:8-26,
  /// lib/d.dart:4-32 and 2 more places.`
  static String messageOf(DuplicatedRegion region, List<RelatedPlace> places) {
    final named = [
      for (final place in places.take(_named))
        '${place.file}:${_linesOf(place.range.startLine, place.range.endLine)}',
    ];
    final more = places.length - named.length;
    final where = switch (more) {
      0 when named.length == 1 => named.single,
      0 => '${named.take(named.length - 1).join(', ')} and ${named.last}',
      1 => '${named.join(', ')} and 1 more place',
      _ => '${named.join(', ')} and $more more places',
    };
    final lines = region.lastLine - region.firstLine + 1;
    return 'This block of $lines ${lines == 1 ? 'line' : 'lines'} is '
        'duplicated at $where.';
  }

  /// The lines from [first] to [last], as `4-32`, or `4` for one line.
  static String _linesOf(int first, int last) =>
      first == last ? '$first' : '$first-$last';

  /// The order of places by their files, and by their ranges in a file.
  static int _compare(RelatedPlace a, RelatedPlace b) {
    final byFile = a.file.compareTo(b.file);
    return byFile != 0 ? byFile : compareRanges(a.range, b.range);
  }
}
