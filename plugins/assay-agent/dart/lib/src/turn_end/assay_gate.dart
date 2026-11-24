import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/src/turn_end/gate_program.dart';
import 'package:assay_agent/src/turn_end/process_tree.dart';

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
/// started and itself. Where it has not ended [grace] later, it is ended
/// with every process it started. The program is never left running.
final class AssayGate implements GateProgram {
  /// Creates the gate program that runs [command], the program assay with
  /// the arguments that come before its own, such as `['assay']`.
  ///
  /// [endRequests] are the requests to end the plugin, which are handed
  /// on; unless given, the interrupt and, but on Windows, the request to
  /// terminate, as the operating system delivers them while the program
  /// runs.
  AssayGate(
    List<String> command, {
    Stream<ProcessSignal>? endRequests,
    this.grace = const Duration(seconds: 10),
  }) : _command = List.unmodifiable(command),
       _endRequests = endRequests;

  final List<String> _command;

  final Stream<ProcessSignal>? _endRequests;

  /// How long the program is given to end by itself once a request to end
  /// was handed on to it.
  final Duration grace;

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
    final [program, ...before] = _command;
    final Process process;
    try {
      process = await Process.start(program, [
        ...before,
        ...['gate', '--scope', 'changed', '--since', request.mark],
        if (changes != null) ...['--changes', changes],
        ...['--reporter', 'json:$result', '--full-report', request.reportPath],
      ], workingDirectory: request.projectRoot);
    } on ProcessException catch (exception) {
      return AssayNotStarted('`$program` could not be started: $exception');
    }
    final (:exitCode, :errors, :endedBy) = await _awaitEnd(process);
    if (endedBy != null) return GateEnded(endedBy);
    final file = File(result);
    return GateFinished(
      exitCode: exitCode,
      result: file.existsSync() ? file.readAsStringSync() : null,
      errors: errors,
    );
  }

  /// Waits for [process] to end, and hands on to it each request to end
  /// that comes meanwhile.
  Future<({int exitCode, String errors, ProcessSignal? endedBy})> _awaitEnd(
    Process process,
  ) async {
    ProcessSignal? endedBy;
    Timer? deadline;
    final listening = _requests().listen(
      (signal) {
        endedBy ??= signal;
        process.kill(signal);
        deadline ??= Timer(grace, () => endProcessTree(process.pid));
      },
      onError: (Object _) {
        // A signal the system does not let a program hear is not heard.
      },
    );
    final errors = process.stderr.transform(utf8.decoder).join();
    final drained = process.stdout.drain<void>();
    try {
      final exitCode = await process.exitCode;
      await drained;
      return (exitCode: exitCode, errors: await errors, endedBy: endedBy);
    } finally {
      deadline?.cancel();
      await listening.cancel();
    }
  }

  Stream<ProcessSignal> _requests() {
    if (_endRequests case final given?) return given;
    final controller = StreamController<ProcessSignal>();
    final heard = <StreamSubscription<ProcessSignal>>[];
    controller
      ..onListen = () {
        for (final signal in [
          ProcessSignal.sigint,
          if (!Platform.isWindows) ProcessSignal.sigterm,
        ]) {
          try {
            heard.add(signal.watch().listen(controller.add));
          } on SignalException {
            continue;
          }
        }
      }
      ..onCancel = () async {
        for (final listening in heard) {
          await listening.cancel();
        }
      };
    return controller.stream;
  }

  static String _written(String path, Map<String, Object?> list) {
    File(path).writeAsStringSync(jsonEncode(list), flush: true);
    return path;
  }
}
