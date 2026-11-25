import 'package:assay_cli/src/changes/new_lines.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:meta/meta.dart';

/// The duplicated code a judgement of the gate was asked to judge: of the
/// files the check `duplicated_code` read and, on a change, of the new
/// lines of each changed file among them.
@immutable
final class GateDuplication {
  /// Creates the duplication of [project], the files the check read by
  /// their paths relative to the project root, and on a change of the new
  /// lines [newLines] of each changed file the check read, by its path. A
  /// file of [newLines] that the check did not read is left out.
  GateDuplication(this.project, {Map<String, NewLines>? newLines})
    : _newLines = newLines == null
          ? null
          : Map.unmodifiable({
              for (final path in project.files.keys) path: ?newLines[path],
            });

  /// The duplication of the files the check read.
  final ReportedDuplication project;

  /// The new lines of each changed file the check read, or `null` in the
  /// project judgement, which judges no change.
  final Map<String, NewLines>? _newLines;

  /// The new code lines of each changed file the check read and how many
  /// of them are duplicated, by the file's path, in the order of the paths;
  /// `null` in the project judgement.
  Map<String, DuplicationCount>? get newLinesByFile => switch (_newLines) {
    null => null,
    final newLines => {
      for (final MapEntry(key: path, value: file) in project.files.entries)
        if (newLines[path] case final lines?) path: _newIn(file, lines),
    },
  };

  /// The new code lines of the change and how many of them are
  /// duplicated; `null` in the project judgement.
  DuplicationCount? get newLines => switch (newLinesByFile) {
    null => null,
    final byFile => DuplicationCount.sum(byFile.values),
  };

  /// The code lines of [file] that [lines] holds, and how many of them are
  /// duplicated.
  static DuplicationCount _newIn(FileDuplication file, NewLines lines) =>
      DuplicationCount(
        codeLines: file.codeLineNumbers.where(lines.contains).length,
        duplicatedLines: file.duplicatedLines.where(lines.contains).length,
      );
}
