import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/project_file_facts.dart';
import 'package:meta/meta.dart';

/// One result of a project-file check, as the check finds it in the files
/// it read, before it becomes a violation of the result.
@immutable
final class ProjectFileFinding {
  /// Creates the result at [range] of the file at [path], at [place] in
  /// it.
  const ProjectFileFinding({
    required this.path,
    required this.range,
    required this.message,
    required this.howToFix,
    this.place = '',
  }) : ofTheWholeFile = false;

  /// Creates the result of the file at [path] as a whole, which has no
  /// meaningful line, as a key store shipped as an asset has none: it is
  /// placed at [wholeFile], and its fingerprint is made of the empty text.
  const ProjectFileFinding.ofTheWholeFile({
    required this.path,
    required this.message,
    required this.howToFix,
  }) : range = wholeFile,
       place = '',
       ofTheWholeFile = true;

  /// The place of a result of a whole file: the empty range at the start
  /// of the file.
  static const wholeFile = ViolationRange(
    startLine: 1,
    startColumn: 1,
    endLine: 1,
    endColumn: 1,
  );

  /// The path of the file the result is in, relative to the project root,
  /// with forward slashes.
  final String path;

  /// Where in the file the result is.
  final ViolationRange range;

  /// Where in its file the result stands by what holds it, not by the text
  /// around it: the path of the element of XML it is in, such as
  /// `manifest/application`, or of the key it is the value of; empty where
  /// the check names none. With the text of [range] it tells the result
  /// from the others of its check in its file, as its fingerprint is made
  /// of them.
  final String place;

  /// What is wrong. It names the kind of what is wrong and never a secret
  /// the file holds.
  final String message;

  /// One line that says how to fix it.
  final String howToFix;

  /// Whether the result is of the file as a whole, with no meaningful
  /// line.
  final bool ofTheWholeFile;

  /// This result at [place] in its file: a result at a line, whose place a
  /// check names, such as the keys of a property list down to it.
  ProjectFileFinding placedAt(String place) => ProjectFileFinding(
    path: path,
    range: range,
    message: message,
    howToFix: howToFix,
    place: place,
  );
}

/// The implementation of one project-file check: what it finds in the
/// files that the run of the checks reads for it.
///
/// A check reads its files through the facts of the run, so that a file
/// two checks read is read once, and it says there which file it could not
/// judge, and why. Every result is advisory, and a result placed in an
/// excluded path, or in a path that the check's own `exclude` covers, is
/// left out by the run of the checks and not by the check.
abstract interface class ProjectFileAnalysis {
  /// The check, by which the configuration names it and switches it.
  ProjectFileCheck get check;

  /// The results of the check in the files of [facts], under the values of
  /// its keys in effect, [parameters], in any order.
  List<ProjectFileFinding> findingsIn(
    ProjectFileFacts facts,
    RuleParameters parameters,
  );
}
