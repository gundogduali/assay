import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/src/turn_end/process_tree.dart';

/// How a run of the program assay ended: its exit code, what it wrote to
/// standard output and to standard error, and the request to end the
/// plugin that came while it ran, if one came.
typedef AssayRunEnd = ({
  int exitCode,
  String output,
  String errors,
  ProcessSignal? endedBy,
});

/// How a run of the program assay is ended where the plugin is asked to
/// end while it runs.
final class EndRequests {
  /// Creates the way to end a run: [requests] are the requests to end the
  /// plugin, which are handed on; unless given, the interrupt and, but on
  /// Windows, the request to terminate, as the operating system delivers
  /// them while the program runs. Where the program has not ended [grace]
  /// after the first, it is ended with every process it started.
  const EndRequests({
    Stream<ProcessSignal>? requests,
    this.grace = const Duration(seconds: 10),
  }) : _requests = requests;

  final Stream<ProcessSignal>? _requests;

  /// How long the program is given to end by itself once a request to end
  /// was handed on to it.
  final Duration grace;

  Stream<ProcessSignal> _stream() {
    if (_requests case final given?) return given;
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
}

/// Runs [command], the program assay with the arguments that come before
/// its own, with [arguments] after them, in [workingDirectory], and waits
/// for it to end.
///
/// While the program runs, a request to end the plugin is handed on to
/// it as [ending] says: assay then ends what it started and itself. Where
/// it has not ended the grace later, it is ended with every process it
/// started. The program is never left running.
///
/// Throws a [ProcessException] where the program cannot be started.
Future<AssayRunEnd> runAssay(
  List<String> command,
  List<String> arguments, {
  String? workingDirectory,
  EndRequests ending = const EndRequests(),
}) async {
  final [program, ...before] = command;
  final process = await Process.start(program, [
    ...before,
    ...arguments,
  ], workingDirectory: workingDirectory);
  ProcessSignal? endedBy;
  Timer? deadline;
  final listening = ending._stream().listen(
    (signal) {
      endedBy ??= signal;
      process.kill(signal);
      deadline ??= Timer(ending.grace, () => endProcessTree(process.pid));
    },
    onError: (Object _) {
      // A signal the system does not let a program hear is not heard.
    },
  );
  final output = process.stdout.transform(_text).join();
  final errors = process.stderr.transform(_text).join();
  try {
    // Waited for together, so that nothing a stream reports goes uncaught
    // while the exit code is awaited.
    final (exitCode, said, complained) = await (
      process.exitCode,
      output,
      errors,
    ).wait;
    return (
      exitCode: exitCode,
      output: said,
      errors: complained,
      endedBy: endedBy,
    );
  } finally {
    deadline?.cancel();
    await listening.cancel();
  }
}

/// A run of the program assay that was ended because the plugin was asked
/// to end while it ran: nothing it would have said is known, and nothing
/// is recorded of it.
final class AssayRunEnded implements Exception {
  /// Creates the end of a run by the request [signal].
  const AssayRunEnded(this.signal);

  /// The request to end the plugin that ended the run.
  final ProcessSignal signal;

  @override
  String toString() => 'the plugin was asked to end by $signal';
}

/// What the program writes, read as UTF-8; a malformed byte is read as the
/// replacement character rather than failing the hook.
const _text = Utf8Decoder(allowMalformed: true);
