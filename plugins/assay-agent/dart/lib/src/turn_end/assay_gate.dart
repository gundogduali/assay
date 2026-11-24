import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/src/assay_program/assay_run.dart';
import 'package:assay_agent/src/turn_end/gate_program.dart';

/// The gate program that runs the user's program assay:
///
///     assay gate --scope changed --since <mark> [--changes <file>]
///         --reporter json:<file> --full-report <path>
///
/// in the project root. The JSON result and the list of changes are files
/// of a temporary directory of their own, which is removed once the run is
/// over.
///
/// While the program runs, a request to end the plugin, an interrupt or a
/// request to terminate, is handed on to it: assay then ends what it
/// started and itself, as [runAssay] says. The program is never left
/// running.
final class AssayGate implements GateProgram {
  /// Creates the gate program that runs [command], the program assay with
  /// the arguments that come before its own, such as `['assay']`.
  ///
  /// [ending] says how a request to end the plugin is handed on.
  AssayGate(List<String> command, {this.ending = const EndRequests()})
    : _command = List.unmodifiable(command);

  final List<String> _command;

  /// How a request to end the plugin that comes while the program runs is
  /// handed on to it.
  final EndRequests ending;

  @override
  Future<GateOutcome> judge(GateRequest request) async {
    final temporary = Directory.systemTemp.createTempSync('assay_agent_gate_');
    try {
      return await _judgeWith(request, temporary.path);
    } finally {
      temporary.deleteSync(recursive: true);
    }
  }

  Future<GateOutcome> _judgeWith(GateRequest request, String temporary) async {
    final separator = Platform.pathSeparator;
    final result = '$temporary${separator}result.json';
    final changes = switch (request.changes) {
      final list? => _written('$temporary${separator}changes.json', list),
      null => null,
    };
    final AssayRunEnd end;
    try {
      end = await runAssay(
        _command,
        [
          ...['gate', '--scope', 'changed', '--since', request.mark],
          if (changes != null) ...['--changes', changes],
          ...[
            '--reporter',
            'json:$result',
            '--full-report',
            request.reportPath,
          ],
        ],
        workingDirectory: request.projectRoot,
        ending: ending,
      );
    } on ProcessException catch (exception) {
      return AssayNotStarted(
        '`${_command.first}` could not be started: $exception',
      );
    }
    if (end.endedBy case final signal?) return GateEnded(signal);
    final file = File(result);
    return GateFinished(
      exitCode: end.exitCode,
      result: file.existsSync() ? file.readAsStringSync() : null,
      errors: end.errors,
    );
  }

  static String _written(String path, Map<String, Object?> list) {
    File(path).writeAsStringSync(jsonEncode(list), flush: true);
    return path;
  }
}
