import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_analysis.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/cross_file/entry_points.dart';

/// `unused_files`: a Dart file that no entry point reaches through
/// imports, exports or parts.
///
/// The entry points are those of [isEntryPoint]. A file that is not
/// judged is never reported: it is an entry point itself, so that a
/// compile error reports nothing in other files.
///
/// The result is of the file as a whole and has no meaningful line: it
/// stands at line 1, column 1, and covers nothing.
final class UnusedFiles implements CrossFileAnalysis {
  /// Creates the check.
  const UnusedFiles();

  /// What a result of the check says.
  static const message =
      'No entry point reaches this file through imports, exports or parts.';

  /// How to fix a result of the check.
  static const howToFix =
      'Delete the file if nothing needs it, or import it where it is used.';

  static const _start = ViolationRange(
    startLine: 1,
    startColumn: 1,
    endLine: 1,
    endColumn: 1,
  );

  @override
  CrossFileCheck get check => CrossFileCheck.unusedFiles;

  @override
  List<CrossFileFinding> findingsIn(ProjectFacts project) {
    final reached = reachedFiles(project);
    return [
      for (final file in project.files)
        if (!reached.contains(file.path))
          CrossFileFinding(
            path: file.path,
            range: _start,
            message: message,
            howToFix: howToFix,
            ofTheWholeFile: true,
          ),
    ];
  }
}
