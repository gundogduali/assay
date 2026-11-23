import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/baseline/baseline_matching.dart';
import 'package:assay_cli/src/fingerprint/fingerprint.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';

/// The run that gave [result], as far as a baseline is concerned: what
/// [matchBaseline] is given.
///
/// Its violations are those [result] reports, and the files it judged are
/// the judged files of [result]: a file that does not compile is not among
/// them. [goneFiles] are the files the baseline names that are in the
/// project no longer, as [filesGoneFrom] finds them, and [judgesRule] says
/// whether an engine that took part in the run is responsible for the rule
/// of that name.
BaselineRun baselineRunOf(
  AssayResult result, {
  required Iterable<String> goneFiles,
  required bool Function(String rule) judgesRule,
}) => BaselineRun(
  violations: [
    for (final violation in result.violations) violation.fingerprint,
  ],
  judgedFiles: [
    for (final file in result.files)
      if (file.status == FileStatus.judged) file.path,
  ],
  goneFiles: goneFiles,
  judgesRule: judgesRule,
);

/// The files that [baseline] names and that are in [project] no longer:
/// they are gone, and their entries no longer match.
///
/// [paths] are the absolute paths a run was given, when it was given any:
/// such a run speaks only for what is at and below them, so a file
/// elsewhere is not looked for.
Iterable<String> filesGoneFrom(
  Project project,
  Baseline baseline, {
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

  return {for (final entry in baseline.entries) entry.file}.where(isGone);
}

/// What removing the entries that no longer match made of a baseline file:
/// the baseline the entries were removed from, what is left of it, the
/// violations of the run that it knows, and what to tell the person when
/// the file could not be written, in which case all of it is left.
typedef ShrunkBaseline = ({
  Baseline held,
  Baseline left,
  Set<Fingerprint> known,
  String? failure,
});

/// Removes from [file] the entries that no longer match for [run]: the
/// baseline shrinks by itself as a command judges.
///
/// They are removed from the baseline as the file holds it at that moment,
/// which is read again for it under the lock of the file: what another run
/// added to the file while this one judged stays, and is matched like the
/// rest. [baseline] is what the file held when the run began, and what is
/// taken where the file is there no longer.
ShrunkBaseline removeNoLongerMatching(
  BaselineFile file,
  Baseline baseline,
  BaselineRun run,
) {
  var held = baseline;
  var match = matchBaseline(baseline, run);
  String? failure;
  Baseline? left;
  try {
    left = file.update((now) {
      if (now == null) return null;
      held = now;
      match = matchBaseline(now, run);
      final shrunk = now.without(match.noLongerMatching);
      return shrunk.size == now.size ? null : shrunk;
    });
  } on FileSystemException catch (exception) {
    failure = baselineNotWritten(exception);
  } on BaselineException catch (exception) {
    failure =
        'assay could not write the baseline to `${Baseline.fileName}`: '
        '${exception.message}';
  }
  return (
    held: held,
    left: failure == null ? left ?? held : held,
    known: match.known,
    failure: failure,
  );
}
