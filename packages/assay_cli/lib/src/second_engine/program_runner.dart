import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:assay_cli/src/second_engine/process_tree.dart';

/// What a program gave when it ran: its exit code and what it wrote.
typedef ProgramRun = ({int exitCode, String stdout, String stderr});

/// Runs the program [executable] with [arguments] in [workingDirectory] and
/// gives what it wrote when it has ended.
///
/// It throws a [ProcessException] when the program cannot be started, and a
/// [FormatException] when what the program wrote is not text. A runner that
/// ends a program which runs too long throws a [TimeoutException].
typedef ProgramRunner =
    Future<ProgramRun> Function(
      String executable,
      List<String> arguments, {
      required String workingDirectory,
    });

/// The processes that the runners of this program started and that have
/// not ended, by their identifiers.
final Set<int> _running = {};

/// Ends every process that a [processRunner] of this program started and
/// that has not ended, each with every process it started in turn: what a
/// program does that is told to end before its work is done. A process
/// that is left to itself then runs on with no one to read what it
/// reports, as the standard analysis command does with its analysis
/// server.
void endStartedProcesses() => _running.toList().forEach(endProcessTree);

/// The runner that starts a new process of the operating system and ends
/// it when it has run for [timeLimit], with every process it started:
/// the standard analysis command starts an analysis server, which would
/// run on without it. It ends them in the same way when [stopAsked]
/// completes while the process runs, and [endStartedProcesses] ends them
/// while the process runs.
///
/// What the program wrote is what it had written when it ended. A process
/// that it left behind can hold its output open for as long as it likes:
/// it is not waited for, and what it writes later is nobody's report.
ProgramRunner processRunner(Duration timeLimit, Future<void> stopAsked) =>
    (executable, arguments, {required workingDirectory}) async {
      final process = await Process.start(
        executable,
        arguments,
        workingDirectory: workingDirectory,
      );
      var runs = true;
      // Nothing happens between the start of the process and this line:
      // a process that runs is always one that can be ended.
      _running.add(process.pid);
      unawaited(
        stopAsked.then((_) {
          if (runs) endProcessTree(process.pid);
        }),
      );
      // What the program writes is read as it comes, so that the program
      // is never held up by a pipe that is full. What is left unread when
      // the program is ended is of no use to anyone.
      final stdout = _Written(process.stdout);
      final stderr = _Written(process.stderr);
      final exitCode = await process.exitCode
          .timeout(
            timeLimit,
            onTimeout: () {
              endProcessTree(process.pid);
              throw TimeoutException('The program ran too long', timeLimit);
            },
          )
          // The identifier of a process that has ended can be the one of
          // another process later.
          .whenComplete(() {
            runs = false;
            _running.remove(process.pid);
            stdout.readNoLongerThan(_Written.followsWithin);
            stderr.readNoLongerThan(_Written.followsWithin);
          });
      return (
        exitCode: exitCode,
        stdout: await stdout.text,
        stderr: await stderr.text,
      );
    };

/// What a program writes to one of its two outputs, read as it comes.
final class _Written {
  _Written(Stream<List<int>> output)
    : _reading = output.listen(null, cancelOnError: true) {
    _reading
      ..onData(_bytes.add)
      ..onDone(_end)
      ..onError((Object error, StackTrace trace) {
        if (!_ended.isCompleted) _ended.completeError(error, trace);
      });
    // An output that fails is reported by whoever asks for the text.
    unawaited(_ended.future.then((_) {}, onError: (_) {}));
  }

  /// How long after a program has ended the rest of what it wrote is
  /// waited for. The output of a program is closed when it ends, unless a
  /// process it left behind holds it open.
  static const followsWithin = Duration(seconds: 2);

  /// In how many steps [followsWithin] is waited. Each step lets what the
  /// program had written arrive first, however long the loop was held up
  /// before: a wait in one piece could end before the last of it is read.
  static const _steps = 20;

  final _bytes = BytesBuilder(copy: false);

  final _ended = Completer<void>();

  final StreamSubscription<List<int>> _reading;

  /// What the program wrote, once its output is closed or read no longer.
  ///
  /// Throws a [FormatException] when it is not text.
  Future<String> get text async {
    await _ended.future;
    return utf8.decode(_bytes.takeBytes());
  }

  /// Reads the output for [limit] at the most from now on, and no longer:
  /// what the program is left with is what was read by then.
  void readNoLongerThan(Duration limit) => unawaited(_stopAfter(limit));

  Future<void> _stopAfter(Duration limit) async {
    for (var step = 0; step < _steps && !_ended.isCompleted; step++) {
      await Future<void>.delayed(limit ~/ _steps);
    }
    if (_ended.isCompleted) return;
    await _reading.cancel();
    _end();
  }

  void _end() {
    if (!_ended.isCompleted) _ended.complete();
  }
}
