import 'dart:io';

import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:path/path.dart' as p;

/// The full reports of the gate, under `.dart_tool/assay/reports/` of the
/// project.
///
/// The message of the gate is cut to its budget; the full report is the
/// console form of the same result with nothing cut, and the message names
/// its path. There is one report file for each session and
/// scope: a gate run replaces the report of the run before.
final class GateReports {
  /// Creates the reports of the project at the directory [projectRoot].
  GateReports(this.projectRoot);

  /// The directory of the reports, relative to the project root, with
  /// forward slashes.
  static const directory = '.dart_tool/assay/reports';

  /// The absolute path of the project root.
  final String projectRoot;

  /// The path of the full report of a gate run of [scope] in [session],
  /// relative to the project root, with forward slashes. [session] is the
  /// identifier of the session, or `null` for a judgement outside one.
  ///
  /// It is what a gate run gives the decision as its report path.
  static String pathOf({required ResultScope scope, String? session}) {
    final name = [
      'gate',
      scope.key,
      if (session != null) SessionStore.fileNameOf(session),
    ].join('-');
    return '$directory/$name.txt';
  }

  /// Writes the full report of [outcome] to its report path, followed by
  /// [closing]: what a gate run adds of its own, such as its timings.
  ///
  /// Throws an [ArgumentError] when the report path is not a file in
  /// [directory]: the gate writes nothing outside `.dart_tool/assay/`. A
  /// file that cannot be written is a [FileSystemException].
  void write(GateOutcome outcome, {String closing = ''}) {
    final path = outcome.reportPath;
    if (p.posix.dirname(path) != directory || p.posix.normalize(path) != path) {
      throw ArgumentError.value(
        path,
        'outcome.reportPath',
        'The full report of the gate is a file in `$directory`',
      );
    }
    final report = closing.isEmpty
        ? outcome.fullReport
        : '${outcome.fullReport}\n$closing';
    File(p.joinAll([projectRoot, ...p.posix.split(path)]))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(report);
  }
}
