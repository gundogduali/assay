import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/baseline/baseline_matching.dart';
import 'package:assay_cli/src/baseline/baseline_run.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/baseline_update.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/gate/both_engines.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_box.dart';
import 'package:assay_cli/src/reporters/console_gate_blocks.dart';
import 'package:assay_cli/src/reporters/console_result_head.dart';
import 'package:assay_cli/src/reporters/console_spans.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/result/result.dart';

/// `baseline`: the two commands on the baseline of the project, `status`
/// and `update`.
final class BaselineCommand extends Command<int> {
  /// Creates the command.
  BaselineCommand(this._environment) {
    addSubcommand(_StatusCommand(_environment));
    addSubcommand(_UpdateCommand(_environment));
  }

  final CommandEnvironment _environment;

  @override
  String get name => 'baseline';

  @override
  String get description =>
      'Shows and maintains the baseline: the record of the violations the '
      'project already had.';

  @override
  void printUsage() => _environment.out.writeln(usage);
}

/// A command on the baseline. It judges the whole project with both
/// engines and runs the cross-file checks on it, as the gate does, so that
/// it speaks for every violation the baseline holds: those of assay's
/// rules, the SDK lints and the analyzer's own warnings that the standard
/// analysis command reports, and the results of the cross-file checks. It
/// matches what they found with the baseline, and prints one summary for a
/// person.
///
/// It could not run, and changes nothing, when the standard analysis
/// command could not be run or did not end within its time limit.
abstract class _BaselineSubcommand extends AssayCommand {
  _BaselineSubcommand(super.environment);

  /// The command as a person types it after the name of the program.
  String get commandLine => 'baseline $name';

  /// What the command does with [baseline], the baseline of the project or
  /// `null` when it has none, and with [result], what the two engines
  /// found: what it prints, and its exit code. [matchOf] says what a
  /// baseline says of [result], and [result] of the baseline.
  FutureOr<int> conclude(
    Baseline? baseline,
    AssayResult result,
    BaselineMatch Function(Baseline baseline) matchOf,
    BaselineFile file,
  );

  @override
  Future<int> run() async {
    if (argResults?.rest case [final first, ...]) {
      usageException(
        '`$commandLine` takes no argument, and was given `$first`.',
      );
    }
    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      return await _runIn(project);
    } finally {
      await project.dispose();
    }
  }

  /// Judges [project] with both engines and concludes from what they found
  /// and what its baseline file holds.
  Future<int> _runIn(Project project) async {
    final file = BaselineFile(project.root);
    final (:baseline, :errors) = readBaseline(file);
    final judged =
        await BothEngines(
          rules: environment.rules,
          secondEngine: environment.secondEngine,
        ).judge(
          project,
          project.readConfiguration(environment.rules),
          command: JudgingCommand(
            commandLine,
            otherConfigurationErrors: errors,
            crossFile: true,
            projectFiles: true,
          ),
        );
    final result = judged.merged();
    if (result.configuration.errors.isNotEmpty) {
      // Nothing was judged, so nothing is known of the baseline.
      environment.out.writeAsItIs(consoleReporter.report(result));
      return ExitCodes.configurationOrUsageError;
    }
    return conclude(
      baseline,
      result,
      (baseline) => matchBaseline(
        baseline,
        judged.forTheBaseline(
          result,
          goneFiles: filesGoneFrom(project, baseline),
        ),
      ),
      file,
    );
  }

  /// Prints [boxes] below the head of [result], the box that names the
  /// command, the preset, the rules and the files.
  void printBoxes(AssayResult result, List<ConsoleBox> boxes) => environment.out
      .write(page.drawn([ResultHead(style).box(result), ...boxes]));

  /// The last box: titled [title] behind the mark of what is in order,
  /// green, where [inOrder], and else behind that of what is reported and
  /// makes nothing fail, yellow; with the [parts] in a row and below them
  /// what to do [next], when there is something to do.
  ConsoleBox summaryBox(
    String title,
    List<String> parts, {
    String? next,
    bool inOrder = true,
  }) => ConsoleBox(
    '${inOrder ? style.passMark : style.noticeMark} $title',
    [
      BoxText.of(style.joined(parts)),
      if (next != null)
        BoxText([
          Span(style.arrow),
          Span('Next: $next'),
        ], hanging: style.arrow.length + 1),
    ],
    tone: inOrder ? BoxTone.inOrder : BoxTone.notice,
  );

  /// What the command prints and returns in a project without a baseline.
  int concludeWithoutBaseline(AssayResult result) {
    printBoxes(result, [
      summaryBox(
        'No baseline',
        ['${Baseline.fileName} does not exist'],
        next: 'run `assay baseline update --add` to create one.',
        inOrder: false,
      ),
    ]);
    return ExitCodes.pass;
  }
}

/// `baseline status`: prints the baseline's size, its growth records and
/// how many entries no longer match. It changes nothing.
final class _StatusCommand extends _BaselineSubcommand {
  _StatusCommand(super.environment);

  @override
  String get name => 'status';

  @override
  String get description =>
      "Prints the baseline's size, its growth records and how many entries "
      'no longer match. Changes nothing.';

  @override
  int conclude(
    Baseline? baseline,
    AssayResult result,
    BaselineMatch Function(Baseline baseline) matchOf,
    BaselineFile file,
  ) {
    if (baseline == null) return concludeWithoutBaseline(result);
    final match = matchOf(baseline);
    final stale = match.noLongerMatching.length;
    printBoxes(result, [
      ?_growthRecords(baseline),
      summaryBox(
        'Baseline',
        [
          entriesText(baseline.size),
          if (stale == 1) '1 no longer matches' else '$stale no longer match',
          if (match.notJudged.isNotEmpty)
            '${match.notJudged.length} not judged',
        ],
        next: switch (stale) {
          0 => null,
          1 => 'run `assay baseline update` to remove it.',
          _ => 'run `assay baseline update` to remove them.',
        },
        inOrder: stale == 0,
      ),
    ]);
    return ExitCodes.pass;
  }

  /// The box of the growth records of [baseline], or `null` when it has
  /// none: each with its sequence number, its time and the number of
  /// entries added.
  ConsoleBox? _growthRecords(Baseline baseline) {
    if (baseline.growth.isEmpty) return null;
    return ConsoleBox('Growth records', [
      growthRecordTable(baseline.growth, number: '#', time: 'When'),
    ], right: '${baseline.growth.length}');
  }
}

/// `baseline update`: removes the entries that no longer match. With
/// `--add` it also adds every violation that is not in the baseline, which
/// is the one way to grow the baseline and the way to create it; a run that
/// adds entries leaves one growth record. Where it wrote the baseline file
/// and standard output is closed, so that nobody was told, it names the
/// file on standard error and exits with the code of a program that could
/// not run.
final class _UpdateCommand extends _BaselineSubcommand {
  _UpdateCommand(super.environment) {
    argParser.addFlag(
      _addFlag,
      negatable: false,
      help:
          'Also add every violation that is not in the baseline, under a '
          'new growth record. Creates the baseline when there is none.',
    );
  }

  static const _addFlag = 'add';

  @override
  String get name => 'update';

  @override
  String get description =>
      'Removes the entries that no longer match; with --add, also records '
      'every violation that is not in the baseline.';

  bool get _adds => argResults?.flag(_addFlag) ?? false;

  @override
  String get commandLine =>
      _adds ? '${super.commandLine} --$_addFlag' : super.commandLine;

  @override
  Future<int> conclude(
    Baseline? baseline,
    AssayResult result,
    BaselineMatch Function(Baseline baseline) matchOf,
    BaselineFile file,
  ) async {
    if (baseline == null && !_adds) return concludeWithoutBaseline(result);
    final BaselineUpdate update;
    try {
      update = _written(file, matchOf);
    } on FileSystemException catch (exception) {
      environment.err.writeln(baselineNotWritten(exception));
      return ExitCodes.couldNotRun;
    } on BaselineException catch (exception) {
      environment.err.writeln(
        'assay could not write the baseline to `${Baseline.fileName}`: '
        '${exception.message}',
      );
      return ExitCodes.couldNotRun;
    }
    printBoxes(result, [
      summaryBox(
        'Baseline ${update.outcome}',
        [
          ...update.parts,
          if (result.filesNotJudged > 0)
            '${ConsoleStyle.count(result.filesNotJudged, 'file')} not judged',
        ],
        next: update.changed ? 'commit `${Baseline.fileName}`.' : null,
      ),
    ]);
    return _exitCodeOf(update);
  }

  /// The exit code of a run that made [update] of the baseline and has
  /// printed it.
  ///
  /// A baseline file that was written and could not be reported, because
  /// standard output is closed, is named on standard error, and the run
  /// ends as one that could not run: it never ends as if all were said.
  /// What reads the output of a run that wrote nothing may go without a
  /// word.
  Future<int> _exitCodeOf(BaselineUpdate update) async {
    if (!update.changed || await environment.out.delivered()) {
      return ExitCodes.pass;
    }
    environment.err.writeln(
      'assay $commandLine: `${Baseline.fileName}` was ${update.outcome}, '
      'and that could not be reported: standard output is closed.',
    );
    return ExitCodes.couldNotRun;
  }

  /// Writes to [file] what the command makes of the baseline, and gives
  /// what it made of it. [matchOf] says what a baseline says of what the
  /// engines found.
  ///
  /// The baseline is the one [file] holds at this moment, which is read
  /// again for it, and no other run of assay writes the file before the
  /// new one is in place: what was added to the baseline while the engines
  /// ran stays. A baseline file that is gone since then is not written
  /// anew unless the command adds.
  ///
  /// Throws a [FileSystemException] when the file cannot be written, and a
  /// [BaselineException] when it cannot be read as a baseline any more.
  BaselineUpdate _written(
    BaselineFile file,
    BaselineMatch Function(Baseline baseline) matchOf,
  ) {
    var update = BaselineUpdate.none;
    file.update((held) {
      if (held == null && !_adds) return null;
      update = _updateOf(held, matchOf(held ?? Baseline.empty));
      return update.changed ? update.after : null;
    });
    return update;
  }

  /// What the command makes of [baseline], the baseline of the project or
  /// `null` where it has none, which [match] was matched with as an empty
  /// one: without the entries that no longer match, and with `--add` with
  /// every violation that is not in it.
  BaselineUpdate _updateOf(Baseline? baseline, BaselineMatch match) {
    final before = baseline ?? Baseline.empty;
    final shrunk = before.without(match.noLongerMatching);
    final after = _adds
        ? shrunk.adding(match.newViolations, at: environment.now())
        : shrunk;
    return BaselineUpdate(
      after: after,
      removed: before.size - shrunk.size,
      added: after.size - shrunk.size,
      created: baseline == null,
    );
  }
}
