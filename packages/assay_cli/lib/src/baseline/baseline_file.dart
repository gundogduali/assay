import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:path/path.dart' as p;

/// The baseline file of a project on disk: `assay_baseline.json` at the
/// project root.
final class BaselineFile {
  /// Creates the baseline file of the project at the directory
  /// [projectRoot]. Nothing is read or written yet.
  BaselineFile(String projectRoot)
    : path = p.join(projectRoot, Baseline.fileName);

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

  /// Writes [baseline] to the file, in place of what it held.
  ///
  /// The text is whole before it takes the place of the old one, so a
  /// reader never finds a part of it. Throws a [FileSystemException] when
  /// the file cannot be written; what it held is then as it was.
  void write(Baseline baseline) {
    final written = File('$path.$pid.new')
      ..writeAsStringSync(baseline.toText(), flush: true);
    try {
      written.renameSync(path);
    } on FileSystemException {
      written.deleteSync();
      rethrow;
    }
  }
}
