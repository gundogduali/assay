import 'dart:io';

import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/gate/change_under_judgement.dart';
import 'package:assay_cli/src/gate/changed_files_origin.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/gate/judged_change.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/gate_run_facts.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// The record of the change that [judged] holds, in [project], as a result
/// of the gate names it; `null` where it cannot be said what the change
/// holds, because git does not name its files or nothing says what the
/// change is.
///
/// The paths are those [judged] found where they still hold. Where they
/// have to be asked for again, as under a configuration in error, which
/// asks for none, or after the run removed entries from the baseline file,
/// [origin] gives where they come from now.
///
/// The record is taken once the baseline file is written: what it holds is
/// what the next run finds.
ChangeRecord? recordedChange(
  Project project,
  JudgedChange judged, {
  required ChangedFilesOrigin Function() origin,
}) {
  final changes = judged.changes;
  final paths = judged.paths;
  if (changes != null && paths != null) {
    return _record(
      project,
      from: changes.from,
      paths: paths,
      separateRepositories: changes.separateRepositories,
    );
  }
  try {
    final (:source, :from, warning: _) = origin();
    return _record(
      project,
      from: from,
      paths: (changed: source.changedFiles(), deleted: source.deletedFiles()),
      separateRepositories: ChangeUnderJudgement.separateRepositoriesIn(
        project,
        source,
      ),
    );
  } on GitFailure {
    return null;
  } on NoChangeToJudge {
    return null;
  }
}

/// The record of the change of [paths] in [project], with every file of it
/// but those under `.dart_tool/`, each changed one with the digest of what
/// it holds now.
ChangeRecord _record(
  Project project, {
  required String from,
  required ChangedPaths paths,
  required List<String> separateRepositories,
}) => ChangeRecord(
  from: from,
  files: {
    for (final file in paths.changed.where(_isOfTheChange))
      file: _digestOf(project.absolutePath(file)),
  },
  deleted: paths.deleted.where(_isOfTheChange),
  separateRepositories: separateRepositories,
);

/// The SHA-256 digest of what the file at [path] holds, in hexadecimal, or
/// `null` when it cannot be read.
String? _digestOf(String path) {
  try {
    return '${sha256.convert(File(path).readAsBytesSync())}';
  } on FileSystemException {
    return null;
  }
}

/// Whether [file] is part of the change as a result records it: every file
/// but one under `.dart_tool/`, where the tools of Dart, and assay among
/// them, write at every run, so that with those files no two states of a
/// change would ever be the same.
bool _isOfTheChange(String file) =>
    !p.posix.split(p.posix.dirname(file)).contains('.dart_tool');
