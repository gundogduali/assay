import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_matching.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';

/// The run that gave [result], as far as [baseline] is concerned: what
/// [matchBaseline] is given.
///
/// Its violations are those [result] reports, and the files it judged are
/// the judged files of [result]: a file that does not compile is not among
/// them. [judgesRule] says whether an engine that took part in the run is
/// responsible for the rule of that name.
///
/// A file that [baseline] names and that is in [project] no longer is gone,
/// and its entries no longer match. [paths] are the absolute paths the run
/// was given, when it was given any: such a run speaks only for what is at
/// and below them, so a file elsewhere is not looked for.
BaselineRun baselineRunOf(
  AssayResult result, {
  required Baseline baseline,
  required Project project,
  required bool Function(String rule) judgesRule,
  List<String> paths = const [],
}) {
  final context = project.pathContext;
  bool isAsked(String file) =>
      paths.isEmpty ||
      paths.any((path) => path == file || context.isWithin(path, file));
  bool isGone(String file) {
    final path = project.absolutePath(file);
    return isAsked(path) && !project.exists(path);
  }

  return BaselineRun(
    violations: [
      for (final violation in result.violations) violation.fingerprint,
    ],
    judgedFiles: [
      for (final file in result.files)
        if (file.status == FileStatus.judged) file.path,
    ],
    goneFiles: {for (final entry in baseline.entries) entry.file}.where(isGone),
    judgesRule: judgesRule,
  );
}
