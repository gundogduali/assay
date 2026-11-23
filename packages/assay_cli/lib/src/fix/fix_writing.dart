import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/fix/fix_plan.dart';
import 'package:assay_cli/src/init/edited_file.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:meta/meta.dart';

/// What became of one file of a fix plan when `assay fix` wrote it.
enum FileOutcome {
  /// The file holds its fixes now.
  written,

  /// The fixes change nothing in the file: each of its violations with a
  /// fix was left for the next run, or its fix gave nothing to apply.
  unchanged,

  /// The file was not written: it changed on disk after it was judged, and
  /// the fixes were written for the text it had then.
  changedMeanwhile,

  /// The file was written, did not compile then, and holds its text from
  /// before the fixes again.
  putBack,

  /// The file was written, did not compile then, and could not be put back
  /// as it was: it changed again on disk before that, or could not be
  /// written.
  brokenByFix,

  /// The file could not be read or written.
  notWritten;

  /// Whether `assay fix` fails for a file with this outcome, as a run that
  /// could not do what it was asked: the file could not be written, or it
  /// was left not compiling.
  bool get failsTheRun => this == notWritten || this == brokenByFix;
}

/// What became of one file of a fix plan, with what says why where it was
/// not written as planned.
@immutable
final class WrittenFile {
  /// Creates the record of [fixes] with its [outcome], for the reason
  /// [reason].
  const WrittenFile(this.fixes, this.outcome, {this.reason});

  /// What the fixes were to do to the file.
  final FileFixes fixes;

  /// What became of the file.
  final FileOutcome outcome;

  /// Why the file was not written as planned, as a clause: what the
  /// operating system said, or the first compile error the fixes caused.
  final String? reason;
}

/// Writes the files of [plan] that its fixes change, in the project
/// [project] judged under [configuration] with [rules], and says what
/// became of each file of the plan, in its order.
///
/// Each file is written once, with all its fixes, in one step: the new text
/// is whole before it takes the place of the old one, and the file keeps
/// its mode, its byte order mark and its line breaks. A file whose text on
/// disk is no longer the one its fixes were written for is not written.
///
/// The files written are judged again. A fix must never leave the project
/// broken: a file that does not compile after its fixes gets its text from
/// before them back.
Future<List<WrittenFile>> writeFixes(
  FixPlan plan,
  Project project,
  Configuration configuration,
  RuleRegistry rules,
) async {
  final outcomes = <FileFixes, WrittenFile>{};
  final written = <FileFixes, EditedFile>{};
  for (final fixes in plan.files) {
    if (!fixes.changes) {
      outcomes[fixes] = WrittenFile(fixes, FileOutcome.unchanged);
      continue;
    }
    final edited = EditedFile(project.root, fixes.file);
    final refusal = _written(edited, fixes);
    if (refusal == null) {
      written[fixes] = edited;
    } else {
      outcomes[fixes] = refusal;
    }
  }
  for (final record in await _judgedAgain(
    written,
    project,
    configuration,
    rules,
  )) {
    outcomes[record.fixes] = record;
  }
  return [for (final fixes in plan.files) ?outcomes[fixes]];
}

/// Writes the text [fixes] make into [edited], unless what the file holds
/// now is not the text the fixes were written for. `null` when it was
/// written, and else what became of the file.
WrittenFile? _written(EditedFile edited, FileFixes fixes) {
  try {
    if (edited.read() != fixes.before) {
      return WrittenFile(fixes, FileOutcome.changedMeanwhile);
    }
    edited.write(fixes.after);
    return null;
  } on FileSystemException catch (exception) {
    return WrittenFile(
      fixes,
      FileOutcome.notWritten,
      reason: fileErrorText(exception),
    );
  }
}

/// What became of the files [written], each with its file: judged again
/// after the write, each is written, or does not compile and is put back.
Future<List<WrittenFile>> _judgedAgain(
  Map<FileFixes, EditedFile> written,
  Project project,
  Configuration configuration,
  RuleRegistry rules,
) async {
  if (written.isEmpty) return const [];
  final paths = [for (final fixes in written.keys) fixes.path];
  await project.reread(paths);
  final judged = await Engine(rules: rules).judge(
    project,
    configuration,
    paths: paths,
    command: const JudgingCommand('fix'),
  );
  final firstError = <String, CompileError>{};
  for (final error in judged.compileErrors) {
    if (CompileError.codesOfAssay.contains(error.code)) continue;
    firstError.putIfAbsent(error.file, () => error);
  }
  final records = [
    for (final MapEntry(key: fixes, value: edited) in written.entries)
      switch (firstError[fixes.file]) {
        null => WrittenFile(fixes, FileOutcome.written),
        final error => _putBack(edited, fixes, error),
      },
  ];
  await project.reread(paths);
  return records;
}

/// Puts the text [fixes] were written for back into [edited], which the
/// fixes left with [error], as long as the file still holds what the fixes
/// made of it.
WrittenFile _putBack(EditedFile edited, FileFixes fixes, CompileError error) {
  final (line, column) = _placeBefore(
    fixes,
    error.range.startLine,
    error.range.startColumn,
  );
  final reason = '$line:$column: ${firstLineOf(error.message)}';
  try {
    if (edited.read() != fixes.after) {
      return WrittenFile(fixes, FileOutcome.brokenByFix, reason: reason);
    }
    edited.write(fixes.before);
    return WrittenFile(fixes, FileOutcome.putBack, reason: reason);
  } on FileSystemException {
    return WrittenFile(fixes, FileOutcome.brokenByFix, reason: reason);
  }
}

/// The line and column of the text of [fixes] from before the fixes that
/// [line] and [column], one-based, of the text after them come from: the
/// place that a file put back holds the code there at. A place inside the
/// text that an edit wrote is the place of that edit.
(int, int) _placeBefore(FileFixes fixes, int line, int column) {
  final offset = _offsetAt(fixes.after, line, column);
  final edits = [
    ...{for (final fix in fixes.fixed.applied) ...fix.edits},
  ]..sort((a, b) => a.offset.compareTo(b.offset));
  var shift = 0;
  var before = offset;
  for (final edit in edits) {
    final start = edit.offset + shift;
    if (offset < start) break;
    if (offset < start + edit.replacement.length) {
      before = edit.offset;
      shift = 0;
      break;
    }
    shift += edit.replacement.length - edit.length;
    before = offset - shift;
  }
  return _lineAndColumnAt(fixes.before, before);
}

/// The offset in [text] of the one-based [line] and [column].
int _offsetAt(String text, int line, int column) {
  var start = 0;
  for (var at = 1; at < line && start < text.length; at++) {
    final lineFeed = text.indexOf('\n', start);
    if (lineFeed < 0) break;
    start = lineFeed + 1;
  }
  return (start + column - 1).clamp(0, text.length);
}

/// The one-based line and column of [offset] in [text].
(int, int) _lineAndColumnAt(String text, int offset) {
  final before = text.substring(0, offset.clamp(0, text.length));
  final lineStart = before.lastIndexOf('\n') + 1;
  return ('\n'.allMatches(before).length + 1, offset - lineStart + 1);
}
