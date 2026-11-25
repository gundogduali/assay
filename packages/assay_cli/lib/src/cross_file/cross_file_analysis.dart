import 'package:assay/assay.dart';
import 'package:assay_cli/src/cross_file/cross_file_pass.dart';
import 'package:assay_cli/src/duplication/duplicated_regions.dart';
import 'package:meta/meta.dart';

/// One result of a cross-file check, as the check finds it in what the
/// pass collected, before it becomes a violation of the result.
@immutable
final class CrossFileFinding {
  /// Creates the result at [range] of the file at the absolute [path].
  ///
  /// [ofTheWholeFile] says that the result has no meaningful line, as an
  /// unused file has none: its fingerprint is made of the empty text.
  /// [evenWhereExcluded] says that it is placed in a Dart file that
  /// `assay.exclude` or `analyzer.exclude` covers all the same.
  /// [reportedBySdk] is the diagnostic of the SDK that reports the same
  /// defect at the same place. [related] are the other places the result
  /// is about.
  const CrossFileFinding({
    required this.path,
    required this.range,
    required this.message,
    required this.howToFix,
    this.ofTheWholeFile = false,
    this.evenWhereExcluded = false,
    this.reportedBySdk,
    this.related = const [],
  });

  /// The absolute path of the file the result is in: a Dart file of the
  /// project, or another file of it, such as a translation file.
  final String path;

  /// Where in the file the result is.
  final ViolationRange range;

  /// What is wrong.
  final String message;

  /// One line that says how to fix it.
  final String howToFix;

  /// Whether the result is of the file as a whole, with no meaningful
  /// line.
  final bool ofTheWholeFile;

  /// Whether the result is placed in its Dart file although
  /// `assay.exclude` or `analyzer.exclude` covers the file, as a result of
  /// `unused_l10n` is placed in the generated localization class that the
  /// default `assay.exclude` covers. The check's own `exclude` still
  /// leaves it out.
  final bool evenWhereExcluded;

  /// The diagnostic of the SDK that reports the same defect at the same
  /// place, or `null` where none does. The run of the checks leaves the
  /// place to it where the SDK that runs beside assay's engine reports it
  /// under the configuration, so that one defect at one place is one
  /// violation.
  final SdkDiagnostic? reportedBySdk;

  /// The other places of Dart files of the project that the result is
  /// about, each by the absolute path of its file, in the order of their
  /// relative paths and of their places in a file: of a duplicated region,
  /// the other copies of its code. The violation of the result relates the
  /// first of them, as many as a violation holds. Empty for a result of
  /// any other check.
  final List<CodePlace> related;
}

/// The implementation of one cross-file check: what it finds in the facts
/// that the shared pass collected of a whole project.
///
/// A check reads the facts and adds no pass of its own. Every result is
/// advisory, and the place of a result in an excluded path, or in a path
/// that the check's own `exclude` covers, is left out by the run of the
/// checks and not by the check (see [CrossFileFinding.evenWhereExcluded]
/// for the one exception); so is a result whose place the SDK's own
/// diagnostic reports (see [CrossFileFinding.reportedBySdk]).
abstract interface class CrossFileAnalysis {
  /// The check, by which the configuration names it and switches it.
  CrossFileCheck get check;

  /// The results of the check in [project], in any order.
  List<CrossFileFinding> findingsIn(ProjectFacts project);
}
