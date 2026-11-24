import 'dart:io';

import 'package:assay_agent/src/assay_program/assay_run.dart';
import 'package:assay_agent/src/paths.dart';
import 'package:assay_agent/src/session/session_store.dart';

/// What takes the mark of a project: the state of the project at a moment,
/// written to a file, against which assay later judges what changed since.
///
/// The mark is assay's own: the agent plugin keeps the file and hands its
/// path back to assay, and reads nothing in it. It holds the commit that
/// is checked out, the Dart files git ignores, the baseline file and the
/// options files as they are, and on request the results of the cross-file
/// checks that stand.
///
/// It is the seam at which the tests take a mark without the program
/// assay.
abstract interface class ProjectMarker {
  /// Writes the mark of the project at the directory [projectRoot] to the
  /// file at the absolute path [out], with the results of the cross-file
  /// checks that stand where [crossFile] is set.
  ///
  /// Throws a [MarkFailure] when no mark is written.
  Future<void> mark({
    required String projectRoot,
    required String out,
    required bool crossFile,
  });
}

/// The marker that runs the program assay: `assay mark --out <file>`,
/// with `--cross-file` where the results of the cross-file checks are
/// asked for, in the project root.
///
/// While the program runs, a request to end the plugin is handed on to it
/// as it is during the gate, and the program is never left running.
final class AssayMarker implements ProjectMarker {
  /// Creates the marker that runs [command], the program assay with the
  /// arguments that come before its own, such as `['assay']`; [ending]
  /// says how a request to end the plugin is handed on.
  AssayMarker(List<String> command, {this.ending = const EndRequests()})
    : _command = List.unmodifiable(command);

  final List<String> _command;

  /// How a request to end the plugin that comes while the program runs is
  /// handed on to it.
  final EndRequests ending;

  @override
  Future<void> mark({
    required String projectRoot,
    required String out,
    required bool crossFile,
  }) async {
    final program = _command.first;
    final AssayRunEnd run;
    try {
      run = await runAssay(
        _command,
        ['mark', '--out', out, if (crossFile) '--cross-file'],
        workingDirectory: projectRoot,
        ending: ending,
      );
    } on ProcessException catch (exception) {
      throw MarkFailure(
        '`$program` could not be started: ${exception.message}',
        assayMissing: true,
      );
    }
    if (run.endedBy case final signal?) {
      throw MarkFailure(
        '`$program mark` was ended: the plugin was asked to end by $signal',
        endedBy: signal,
      );
    }
    if (run.exitCode != 0) {
      throw MarkFailure(
        '`$program mark` ended with exit code ${run.exitCode}: '
        '${run.errors.trim()}',
      );
    }
  }
}

/// No mark of the project was written.
final class MarkFailure implements Exception {
  /// Creates the failure that [message] describes; [assayMissing] where
  /// the program assay could not be started at all, and [endedBy] where
  /// it was ended because the plugin was asked to end.
  const MarkFailure(this.message, {this.assayMissing = false, this.endedBy});

  /// What failed, as far as it is known.
  final String message;

  /// Whether the program assay could not be started: it is not installed
  /// where the plugin was told it is.
  final bool assayMissing;

  /// The request to end the plugin that ended the program, where one did.
  final ProcessSignal? endedBy;

  @override
  String toString() => message;
}

/// The mark files of the sessions of a project, under
/// `.dart_tool/assay_agent/marks/`: the mark of each session, taken when
/// the session was first observed.
abstract final class MarkFiles {
  /// The directory of the mark files, relative to the project root, with
  /// forward slashes.
  static const directory = '$stateDirectory/marks';

  /// The name of a mark file, with the name that stands for its session:
  /// a mark of a session, named after the process that took it, or a mark
  /// that assay has not put in place yet.
  static final _ownFile = RegExp(
    '^(${SessionStore.fileNamePattern})\\.[0-9]+\\.mark'
    r'(?:\.[0-9]+\.new)?$',
  );

  /// The path, relative to the project root with forward slashes, of the
  /// mark of [session] that this process takes. Two processes that observe
  /// a session at the same moment take a mark each, and the one whose
  /// observation is recorded keeps its file.
  static String pathOf(String session) =>
      '$directory/${SessionStore.fileNameOf(session)}.$pid.mark';

  /// The name that stands for a session in [file], the name of a file in
  /// [directory], or `null` where [file] is no mark file.
  static String? sessionNameIn(String file) =>
      _ownFile.firstMatch(file)?.group(1);
}
