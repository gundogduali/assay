import 'dart:io';

import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:assay_cli/src/result/verdict.dart';
import 'package:path/path.dart' as p;

/// The full reports of the gate, under `.dart_tool/assay/reports/` of the
/// project.
///
/// The full report is the console form of the result with nothing cut, and
/// the result names its path. There is one report file for each scope: a
/// gate run replaces the report of the run before.
final class GateReports {
  /// Creates the reports of the project at the directory [projectRoot].
  GateReports(this.projectRoot);

  /// The directory of the reports, relative to the project root, with
  /// forward slashes.
  static const directory = '.dart_tool/assay/reports';

  /// The absolute path of the project root.
  final String projectRoot;

  /// The path of the full report of a gate run of [scope], relative to
  /// the project root, with forward slashes.
  ///
  /// It is what a gate run gives the decision as its report path, unless
  /// the person chose another.
  static String pathOf({required ResultScope scope}) =>
      '$directory/gate-${scope.key}$_extension';

  /// What the name of a report file ends with.
  static const _extension = '.txt';

  /// Writes the full report of [outcome] to its report path, followed by
  /// [closing]: what a gate run adds of its own, such as its timings.
  ///
  /// Throws an [ArgumentError] when the report path is not a file in
  /// [directory], unless [anywhere] says that the person chose the path:
  /// of its own accord the gate writes nothing outside
  /// `.dart_tool/assay/`. A file that cannot be written is a
  /// [FileSystemException].
  void write(
    GateOutcome outcome, {
    String closing = '',
    bool anywhere = false,
  }) {
    final path = outcome.reportPath;
    if (!anywhere &&
        (p.posix.dirname(path) != directory ||
            p.posix.normalize(path) != path)) {
      throw ArgumentError.value(
        path,
        'outcome.reportPath',
        'The full report of the gate is a file in `$directory`',
      );
    }
    final report = closing.isEmpty
        ? outcome.fullReport
        : '${outcome.fullReport}\n$closing';
    File(
        anywhere && p.isAbsolute(path)
            ? path
            : p.joinAll([projectRoot, ...p.posix.split(path)]),
      )
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(report);
  }
}
