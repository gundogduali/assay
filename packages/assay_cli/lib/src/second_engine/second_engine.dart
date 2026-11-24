import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/second_engine/analysis_report.dart';
import 'package:assay_cli/src/second_engine/program_runner.dart';
import 'package:assay_cli/src/second_engine/second_engine_outcome.dart';

/// The second engine of the gate: the standard analysis command, run on a
/// project and read.
///
/// assay's own engine cannot run SDK lints, so the gate takes them, the
/// analyzer's own warnings and the compile errors from the standard analysis
/// command. This class runs that command, reads its machine-readable
/// report and turns it into what the gate merges with the result of assay's
/// engine. The command is run once, and for a change of more files than
/// one argument list holds in several runs one after the other, whose
/// reports are read as one:
///
/// - A diagnostic whose code is the name of a rule of assay is dropped. The
///   command runs assay's plugin too, and assay's own engine is the one that
///   judges assay's rules. The report does not say which plugin a diagnostic
///   came from, so the names of the rule registry decide.
/// - What the command wrote twice is kept once. It writes every diagnostic
///   of its own twice when a plugin is loaded.
/// - The severity decides what the rest is: an error is a compile error, a
///   warning is a blocking violation and an info is an advisory violation.
///   That holds for an SDK lint, for a warning of the analyzer's
///   own and for a severity the project set in its options file.
///
/// The plugin's work during the call is thrown away.
///
/// The command gets a time limit, which holds for all its runs together.
/// An analysis server that hangs would otherwise hold the gate for ever; a
/// command that has not ended within the limit is stopped, with the
/// analysis server and every other process it started, and the call ends
/// as one that could not be run.
final class SecondEngine {
  /// Creates a second engine that drops the diagnostics named like one of
  /// [rules].
  ///
  /// [dartExecutable] is the `dart` program whose `analyze` command is run:
  /// the one that runs assay unless given. [run] starts it; it is a new
  /// process of the operating system unless given, which is ended when the
  /// call has taken [timeLimit]. The limit holds for a [run] that is given
  /// as well: the call does not wait for it any longer.
  SecondEngine({
    required this.rules,
    String? dartExecutable,
    ProgramRunner? run,
    this.timeLimit = defaultTimeLimit,
  }) : dartExecutable = dartExecutable ?? Platform.resolvedExecutable,
       _given = run;

  /// How long the standard analysis command may run unless a second engine
  /// is given another limit. The command needs seconds on a project of
  /// half a million lines, and a quarter of a minute more when the analysis
  /// server compiles the plugin first; the limit is far above both, so it
  /// ends only a command that hangs.
  static const defaultTimeLimit = Duration(minutes: 5);

  /// assay's rules: a diagnostic under the name of one of them is dropped.
  final RuleRegistry rules;

  /// The `dart` program whose `analyze` command is the standard analysis
  /// command.
  final String dartExecutable;

  /// How long the standard analysis command may run, all its runs
  /// together. A command that has not ended by then is stopped and the call
  /// returns a [SecondEngineFailure]: never a result, and never nothing.
  final Duration timeLimit;

  /// The runner the engine was given, or `null` for a new process of the
  /// operating system.
  final ProgramRunner? _given;

  /// The most bytes the command line of one run of the command has: the
  /// program and its arguments, each counted with the quotes and the space
  /// a command line can hold around it. A change of more files than that
  /// holds is handed to the command in several runs.
  ///
  /// Windows takes 32,767 characters as the command line of a program,
  /// which is the least of the operating systems assay runs on; macOS and
  /// Linux take a megabyte and more. The bound is well under that on every
  /// one of them, so that no run fails by the length of its argument list.
  static const argumentBytesOfOneRun = 20000;

  /// The option that makes the command write its machine-readable report.
  static const _machineReadable = '--format=json';

  /// The exit codes the command ends an analysis with: 0 when it reports
  /// nothing that fails it, and 1, 2 and 3 when the worst it reports is an
  /// info, a warning or an error. Any other says that it did not analyze.
  static const _exitCodesOfAnAnalysis = {0, 1, 2, 3};

  /// Runs the standard analysis command in [project] and returns what it
  /// reported, or that it could not be run.
  ///
  /// [files] are the files to report on, each by its absolute path or by its
  /// path relative to the project root; a directory stands for the files
  /// below it. Each of them has to exist: the command reports on none when
  /// one is missing, and the call then fails. Without [files] the command
  /// reports on the whole project. With an empty list nothing is run and the
  /// result is empty: there is no file to report on, and the command would
  /// take no file to mean the whole project.
  ///
  /// However many [files] there are, the call does not fail by their
  /// number. The command is run once when the paths of the files fit one
  /// argument list of [argumentBytesOfOneRun], and else as often as it
  /// takes, each file named to one run. A file is reported on alike
  /// whatever files are named with it, so the runs together report what
  /// one run would. The whole project is no substitute for the list: asked
  /// for the whole project, the command leaves out the files that a
  /// leading dot hides and those a nested options file excludes, which it
  /// reports on when they are named. When one run fails, the call fails.
  ///
  /// The command runs in a process of its own and the returned future
  /// completes when it has ended, so a caller can start the call, do other
  /// work and wait for the future afterwards. The future never completes
  /// with an error for a command that failed: it completes with a
  /// [SecondEngineFailure]. A failure is never an empty result.
  ///
  /// The packages of [project] have to be resolved, as for the standard
  /// analysis command itself.
  Future<SecondEngineOutcome> judge(
    Project project, {
    Iterable<String>? files,
  }) => start(project, files: files).outcome;

  /// Starts what [judge] does, and returns the run: its outcome, and the
  /// way to stop it. A caller that does other work while the command runs,
  /// and fails at it, stops the run: the command would else run on to its
  /// time limit with no one to read its report.
  SecondEngineRun start(Project project, {Iterable<String>? files}) {
    final stop = _Stop();
    return SecondEngineRun._(_outcomeOf(project, files, stop), stop);
  }

  Future<SecondEngineOutcome> _outcomeOf(
    Project project,
    Iterable<String>? files,
    _Stop stop,
  ) async {
    final watch = Stopwatch()..start();
    final paths = files == null
        ? const <String>[]
        : {for (final file in files) project.absolutePath(file)}.toList();
    if (files != null && paths.isEmpty) {
      return SecondEngineResult(
        compileErrors: const [],
        violations: const [],
        duration: watch.elapsed,
      );
    }
    try {
      final reports = await _reportsOf(project, paths, stop);
      final diagnostics = judgedDiagnostics(reports, project, rules);
      return SecondEngineResult(
        compileErrors: compileErrorsAmong(diagnostics),
        violations: violationsAmong(diagnostics, project),
        duration: watch.elapsed,
      );
    } on CommandFailed catch (failed) {
      return SecondEngineFailure(failed.reason, duration: watch.elapsed);
    }
  }

  /// Runs the command in [project] on [paths], or on the whole project when
  /// there are none, and returns the one line of the report of each run.
  /// No run is started, and none is waited for, once [stop] is asked for.
  Future<List<String>> _reportsOf(
    Project project,
    List<String> paths,
    _Stop stop,
  ) async {
    final watch = Stopwatch()..start();
    final runs = _runsOf(paths);
    final reports = <String>[];
    for (final (index, some) in runs.indexed) {
      try {
        final left = timeLimit - watch.elapsed;
        reports.add(await _reportOf(project, some, left, stop));
      } on CommandFailed catch (failed) {
        if (runs.length == 1) rethrow;
        throw CommandFailed(
          '${failed.reason.substring(0, failed.reason.length - 1)} (run '
          '${index + 1} of ${runs.length}, which the files of the change '
          'were handed over in)',
        );
      }
    }
    return reports;
  }

  /// [paths] as the runs of the command take them, in their order: all of
  /// them in one run where its command line stays within
  /// [argumentBytesOfOneRun], and else as many in each run as do. A path
  /// that is longer than that by itself has a run to itself.
  List<List<String>> _runsOf(List<String> paths) {
    final fixed = [
      dartExecutable,
      ..._alwaysGiven,
    ].fold(0, (bytes, argument) => bytes + _bytesOf(argument));
    final runs = [<String>[]];
    var bytes = fixed;
    for (final path in paths) {
      if (runs.last.isNotEmpty &&
          bytes + _bytesOf(path) > argumentBytesOfOneRun) {
        runs.add([]);
        bytes = fixed;
      }
      runs.last.add(path);
      bytes += _bytesOf(path);
    }
    return runs;
  }

  /// The arguments every run of the command is given.
  static const List<String> _alwaysGiven = ['analyze', _machineReadable];

  /// What [argument] takes of a command line at the most: its bytes, the
  /// quotes around it and the space after it. No operating system counts
  /// more for it: where the length is counted in characters, a character
  /// is one byte or more.
  static int _bytesOf(String argument) =>
      utf8.encode(argument).length + _quotesAndSpace;

  /// The two quotes around an argument and the space after it.
  static const _quotesAndSpace = 3;

  /// Runs the command once in [project] on [paths], or on the whole project
  /// when there are none, and returns the one line of its report. The run
  /// is stopped when it has taken [left], what is left of the time limit,
  /// and when [stop] is asked for.
  Future<String> _reportOf(
    Project project,
    List<String> paths,
    Duration left,
    _Stop stop,
  ) async {
    final run = await _run(project, paths, left, stop);
    final report = LineSplitter.split(
      run.stdout,
    ).firstWhere((line) => line.startsWith('{'), orElse: () => '');
    final said = firstLineOf(run.stderr.isEmpty ? run.stdout : run.stderr);
    final ending = 'exit code ${run.exitCode}${said.isEmpty ? '' : ': $said'}';
    if (report.isEmpty) {
      throw CommandFailed(
        'The standard analysis command gave no report ($ending)',
      );
    }
    if (!_exitCodesOfAnAnalysis.contains(run.exitCode)) {
      throw CommandFailed(
        'The standard analysis command did not finish its analysis ($ending)',
      );
    }
    return report;
  }

  /// Runs the command once in [project] on [paths] and returns what it
  /// gave. The run is stopped when it has taken [left], and when [stop] is
  /// asked for.
  ///
  /// Throws a [CommandFailed] when the command was stopped, did not end in
  /// time, could not be started, or wrote what is no text.
  Future<ProgramRun> _run(
    Project project,
    List<String> paths,
    Duration left,
    _Stop stop,
  ) async {
    try {
      if (stop.isAskedFor) throw const _Stopped();
      if (left <= Duration.zero) throw TimeoutException(null, timeLimit);
      final start = _given ?? processRunner(left, stop.askedFor);
      return await Future.any([
        start(dartExecutable, [
          ..._alwaysGiven,
          ...paths,
        ], workingDirectory: project.root).timeout(left),
        // A runner that is given is not waited for any longer; the process
        // of the runner of the engine's own is ended by that runner.
        stop.askedFor.then((_) => throw const _Stopped()),
      ]);
    } on _Stopped {
      throw CommandFailed(
        'The standard analysis command was stopped before it ended',
      );
    } on TimeoutException {
      throw CommandFailed(
        'The standard analysis command did not end within '
        '${_secondsOf(timeLimit)} and was stopped',
      );
    } on ProcessException catch (exception) {
      throw CommandFailed(
        'The standard analysis command could not be started with '
        '`$dartExecutable`: ${firstLineOf(exception.message)}',
      );
    } on FormatException catch (exception) {
      throw CommandFailed.unreadable(exception);
    }
  }

  /// [limit] in seconds, as a failure names it.
  static String _secondsOf(Duration limit) {
    final milliseconds = limit.inMilliseconds;
    if (milliseconds == Duration.millisecondsPerSecond) return '1 second';
    return milliseconds % Duration.millisecondsPerSecond == 0
        ? '${limit.inSeconds} seconds'
        : '${milliseconds / Duration.millisecondsPerSecond} seconds';
  }
}

/// One run of the second engine that was started: what it ends in, and the
/// way to stop it before it has ended.
final class SecondEngineRun {
  SecondEngineRun._(this.outcome, this._stop);

  /// What the run ends in. It never completes with an error: a run that
  /// was stopped ends in a [SecondEngineFailure].
  final Future<SecondEngineOutcome> outcome;

  final _Stop _stop;

  /// Stops the run, and completes when it has ended: the standard analysis
  /// command is ended with every process it started, and no further run of
  /// it is started. A run that has ended is left as it ended.
  Future<void> stop() async {
    _stop.ask();
    await outcome;
  }
}

/// The request to stop a run of the second engine.
final class _Stop {
  final Completer<void> _asked = Completer<void>();

  /// Whether the run is to stop.
  bool get isAskedFor => _asked.isCompleted;

  /// Completes when the run is to stop.
  Future<void> get askedFor => _asked.future;

  void ask() {
    if (!_asked.isCompleted) _asked.complete();
  }
}

/// A run of the command was stopped before the command had ended.
final class _Stopped implements Exception {
  const _Stopped();

  @override
  String toString() => 'The run of the standard analysis command was stopped.';
}
