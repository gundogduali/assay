import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:path/path.dart' as p;

/// The baseline file of a project on disk: `assay_baseline.json` at the
/// project root.
///
/// A run of assay that changes the file reads it and writes it under one
/// lock, see [update]: of two runs that write at the same time the second
/// builds on what the first wrote. What a write needs besides the file
/// itself, the lock and the new text before it is in place, is kept under
/// `.dart_tool/assay/` of the project and never beside the baseline file,
/// so that nothing of it is ever a file of the project.
final class BaselineFile {
  /// Creates the baseline file of the project at the directory
  /// [projectRoot]. Nothing is read or written yet.
  BaselineFile(String projectRoot)
    : path = p.join(projectRoot, Baseline.fileName),
      _kept = p.joinAll([projectRoot, ...p.posix.split(_keptIn)]);

  /// The directory in which a write keeps its lock and its new text,
  /// relative to the project root, with forward slashes.
  static const _keptIn = '.dart_tool/assay';

  final String _kept;

  /// The absolute path of the file.
  final String path;

  /// The baseline the file holds, or `null` when there is no such file: a
  /// project without a baseline.
  ///
  /// Throws a [BaselineException] when there is a file and it cannot be
  /// read as a baseline. It is never taken for an empty one.
  Baseline? read() {
    final String text;
    try {
      text = File(path).readAsStringSync();
    } on PathNotFoundException {
      return null;
    } on FileSystemException catch (exception) {
      final cause = exception.osError?.message ?? exception.message;
      throw BaselineException('The baseline file cannot be read: $cause.');
    }
    return Baseline.parse(text);
  }

  /// What [read] gives, with a file that cannot be read as a configuration
  /// error, which is returned and not thrown: with it nothing is judged,
  /// and the file is never taken for an empty baseline.
  ({Baseline? baseline, List<ResultConfigurationError> errors}) readOrError() {
    try {
      return (baseline: read(), errors: const []);
    } on BaselineException catch (exception) {
      return (
        baseline: null,
        errors: [
          ResultConfigurationError(
            file: Baseline.fileName,
            key: null,
            message: exception.message,
          ),
        ],
      );
    }
  }

  /// Writes [baseline] to the file, in place of what it held, whatever
  /// that was: see [update] for a write that builds on it.
  ///
  /// The text is whole before it takes the place of the old one, so a
  /// reader never finds a part of it. Throws a [FileSystemException] when
  /// the file cannot be written; what it held is then as it was.
  void write(Baseline baseline) => update((_) => baseline);

  /// Replaces the baseline the file holds with what [change] makes of it,
  /// and returns the baseline the file holds then.
  ///
  /// [change] is given the baseline as the file holds it at that moment,
  /// or `null` where there is no file, and no other run of assay writes
  /// the file before the new text is in place: a lock is held from the
  /// reading to the replacing. A run that read the baseline earlier, and
  /// judged for a while, therefore changes the baseline as it is now, and
  /// what was added to it meanwhile stays. When [change] gives `null`
  /// nothing is written, and the baseline is returned as it was read.
  ///
  /// Throws a [BaselineException] when there is a file that cannot be read
  /// as a baseline, and a [FileSystemException] when the file cannot be
  /// written; what it held is then as it was.
  Baseline? update(Baseline? Function(Baseline? held) change) {
    Directory(_kept).createSync(recursive: true);
    final lock = File(
      p.join(_kept, 'baseline.lock'),
    ).openSync(mode: FileMode.write);
    try {
      lock.lockSync(FileLock.blockingExclusive);
      final held = read();
      final next = change(held);
      if (next == null) return held;
      _replaceWith(next.toText());
      return next;
    } finally {
      lock.closeSync();
    }
  }

  /// Puts [text] in the place of what the file holds. The text is whole,
  /// in a file of its own, before it takes that place, and that file is
  /// removed again when it cannot.
  void _replaceWith(String text) {
    final written = File(p.join(_kept, '${Baseline.fileName}.new'));
    try {
      written
        ..writeAsStringSync(text, flush: true)
        ..renameSync(path);
    } on FileSystemException {
      // The write can have failed before there was such a file.
      if (written.existsSync()) written.deleteSync();
      rethrow;
    }
  }
}

/// What to tell the person when the baseline file could not be written,
/// because of [exception].
String baselineNotWritten(FileSystemException exception) =>
    'assay could not write the baseline to `${Baseline.fileName}`: '
    '${fileErrorText(exception)}.';
