import 'dart:io';

import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:assay_cli/src/result/verdict.dart';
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
    return '$directory/$name$_extension';
  }

  /// What the name of a report file begins with.
  static const _prefix = 'gate-';

  /// What the name of a report file ends with.
  static const _extension = '.txt';

  /// The name that stands for a session in [file], the name of a file in
  /// [directory]: the session whose report of some scope the file is, as
  /// [SessionStore.fileNameOf] names it. `null` where [file] is no report
  /// of a session: the report of a judgement outside one is none, and
  /// neither is a file that [pathOf] does not name.
  static String? sessionNameIn(String file) {
    if (!file.startsWith(_prefix) || !file.endsWith(_extension)) return null;
    final named = file.substring(
      _prefix.length,
      file.length - _extension.length,
    );
    for (final scope in ResultScope.values) {
      if (!named.startsWith('${scope.key}-')) continue;
      final session = named.substring(scope.key.length + 1);
      return SessionStore.isFileName(session) ? session : null;
    }
    return null;
  }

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
