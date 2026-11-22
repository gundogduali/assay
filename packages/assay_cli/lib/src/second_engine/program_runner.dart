import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

/// The runner that starts a new process of the operating system and ends
/// it when it has run for [timeLimit], with every process it started:
/// the standard analysis command starts an analysis server, which would
/// run on without it. It ends them in the same way when [stopAsked]
/// completes while the process runs.
ProgramRunner processRunner(Duration timeLimit, Future<void> stopAsked) =>
    (executable, arguments, {required workingDirectory}) async {
      final process = await Process.start(
        executable,
        arguments,
        workingDirectory: workingDirectory,
      );
      var runs = true;
      unawaited(
        stopAsked.then((_) {
          if (runs) endProcessTree(process.pid);
        }),
      );
      // What the program writes is read as it comes, so that the program
      // is never held up by a pipe that is full. What is left unread when
      // the program is ended is of no use to anyone.
      final stdout = process.stdout.transform(utf8.decoder).join();
      final stderr = process.stderr.transform(utf8.decoder).join();
      unawaited(stdout.then((_) {}, onError: (_) {}));
      unawaited(stderr.then((_) {}, onError: (_) {}));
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
          .whenComplete(() => runs = false);
      return (exitCode: exitCode, stdout: await stdout, stderr: await stderr);
    };
