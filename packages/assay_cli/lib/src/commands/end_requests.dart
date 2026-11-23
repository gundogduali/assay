import 'dart:async';
import 'dart:io';

import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/second_engine/program_runner.dart';

/// Runs [command], the run of the program in [environment], and ends the
/// program when the operating system asks it to end before the command
/// has: on an interrupt, which is what Ctrl-C sends and what an agent can
/// send a hook it cancels, and on the request to terminate.
///
/// The program then ends every process it started, each with the
/// processes that one started: the standard analysis command and its
/// analysis server would run on for minutes with no one to read their
/// report. It writes nothing more to its two outputs, so that no answer
/// is started that the end would cut short, lets what it had written
/// before arrive whole, and exits with the exit code a program has that
/// such a request ended: 128 and the number of the signal, which is 130
/// for an interrupt and 143 for a request to terminate. Asked a second
/// time, it exits at once.
///
/// Windows knows the interrupt alone, and has no way to ask a program to
/// terminate that the program can hear.
Future<int> runUntilAskedToEnd(
  CommandEnvironment environment,
  Future<int> Function() command,
) async {
  final requests = _EndRequests(environment);
  final heard = [
    for (final signal in signalsToEndOn(isWindows: Platform.isWindows))
      ?requests.listenFor(signal),
  ];
  try {
    return await command();
  } finally {
    for (final listening in heard) {
      await listening.cancel();
    }
  }
}

/// The signals the program ends on, on Windows or on another system as
/// [isWindows] says: the interrupt, and the request to terminate where
/// there is one. Windows lets a program hear the interrupt alone, and
/// listening for another signal there fails.
List<ProcessSignal> signalsToEndOn({required bool isWindows}) => [
  ProcessSignal.sigint,
  if (!isWindows) ProcessSignal.sigterm,
];

/// Listens to [requests], the requests of one signal to end, with
/// [onRequest]. An error the stream gives, as the stream of a signal that
/// the operating system does not let a program hear may give one, ends
/// the listening and nothing else: the program runs on without hearing
/// that signal.
StreamSubscription<ProcessSignal> listenToEndRequests(
  Stream<ProcessSignal> requests,
  void Function(ProcessSignal signal) onRequest,
) => requests.listen(
  onRequest,
  onError: (Object _) {
    // The signal cannot be heard; the program runs on all the same.
  },
  cancelOnError: true,
);

/// What is added to the number of a signal to make the exit code of a
/// program that the signal ended.
const _endedBySignal = 128;

final class _EndRequests {
  _EndRequests(this._environment);

  final CommandEnvironment _environment;

  var _asked = false;

  /// Listens for [signal], or returns `null` where the operating system
  /// does not let a program hear it.
  StreamSubscription<ProcessSignal>? listenFor(ProcessSignal signal) {
    try {
      return listenToEndRequests(signal.watch(), _end);
    } on SignalException {
      return null;
    }
  }

  void _end(ProcessSignal signal) {
    final exitCode = _endedBySignal + signal.signalNumber;
    if (_asked) exit(exitCode);
    _asked = true;
    endStartedProcesses();
    final CommandEnvironment(:out, :err) = _environment;
    unawaited(
      Future.wait([out.end(), err.end()]).whenComplete(() => exit(exitCode)),
    );
  }
}
