import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/baseline/baseline_file.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/commands/version_agreement.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/reporters/report_target.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_configuration.dart';
import 'package:path/path.dart' as p;

/// A command of the command-line program. Its result is its exit code.
abstract class AssayCommand extends Command<int> {
  /// Creates a command that runs in [environment].
  AssayCommand(this.environment) {
    argParser.addOption(
      _colourOption,
      help: 'The form of what is written for a person to read.',
      allowed: [for (final choice in ColourChoice.values) choice.name],
      allowedHelp: {
        ColourChoice.auto.name:
            'The form for a terminal when standard output is one, without '
            'colour when NO_COLOR is set; else the plain form.',
        ColourChoice.always.name:
            'The form for a terminal: colour and Unicode marks.',
        ColourChoice.never.name:
            'The plain form: no colour, ASCII characters only.',
      },
      defaultsTo: ColourChoice.auto.name,
    );
  }

  static const _colourOption = 'color';

  /// The name the program is run by, as usage texts and messages write it:
  /// that of the runner, `assay`, also before the command is added to one.
  String get programName => runner?.executableName ?? 'assay';

  /// The name of the option that [addReporterOption] adds.
  static const reporterOption = 'reporter';

  /// Gives the command the `--reporter` option: the reporters its result
  /// is written with, see [reportTargets] and [writeReports]. [only] names
  /// the reporters the command takes; without it, the command takes those
  /// of a command that judges.
  void addReporterOption({Set<String>? only}) {
    final taken = only ?? judgementReporters;
    _reportersTaken = taken;
    final oneDocument = switch (documentReporters.where(taken.contains)) {
      final documents when documents.isEmpty => '',
      final documents when documents.length == 1 =>
        ' Standard output takes one ${documents.single} report at most, '
            'which is one document.',
      final documents =>
        ' Standard output takes one at most of ${documents.join(', ')}, '
            'which each write one document.',
    };
    argParser.addMultiOption(
      reporterOption,
      valueHelp: 'name[:file]',
      help:
          'The reporter to write the result with, and the file to write it '
          'to instead of standard output. Repeatable. The reporters are: '
          "${taken.join(', ')}.$oneDocument",
      defaultsTo: [defaultReporter],
      splitCommas: false,
    );
  }

  /// The names of the reporters the `--reporter` option takes.
  Set<String> _reportersTaken = const {};

  /// The values of the `--reporter` option the command was given. A value
  /// that names no reporter is a usage error, and so are two values that
  /// name the same file: the second report would take the place of the
  /// first. So are two reports that are each one document and both go to
  /// standard output, see [_refuseTwoDocumentsOnStandardOutput].
  List<ReportTarget> get reportTargets {
    final targets = [
      for (final value
          in argResults?.multiOption(reporterOption) ?? const <String>[])
        _targetOf(value),
    ];
    _refuseTwoDocumentsOnStandardOutput(targets);
    final given = <String, ReportTarget>{};
    for (final target in targets) {
      final file = target.file;
      if (file == null) continue;
      final first = given.putIfAbsent(_placeOf(file), () => target);
      if (first == target) continue;
      usageException(
        'The reporters `${first.reporter}` and `${target.reporter}` are '
        'both given the file `$file`, and the second report would take the '
        'place of the first. Name a file of its own for each.',
      );
    }
    return targets;
  }

  /// Ends the command with a usage error when two of [targets] are each
  /// one document and both go to standard output: the stream would hold
  /// two documents, and what reads it as one could read neither. A report
  /// that is lines, the console report or the one for GitHub, stands
  /// beside a document and beside other lines, as it always did.
  void _refuseTwoDocumentsOnStandardOutput(List<ReportTarget> targets) {
    final documents = [
      for (final target in targets)
        if (target.file == null && target.isOneDocument) target.reporter,
    ];
    if (documents case [final first, final second, ...]) {
      usageException(
        'The reporters `$first` and `$second` both write to standard '
        'output, each a document of its own, and what reads standard '
        'output could read neither. Name a file for one of them, such as '
        '`$second:<file>`.',
      );
    }
  }

  /// Where [file] is, a report file as a `--reporter` option names it: by
  /// one path for every way of naming the same place from the directory
  /// the command runs in.
  String _placeOf(String file) =>
      p.canonicalize(p.join(environment.workingDirectory, file));

  ReportTarget _targetOf(String value) {
    final ReportTarget target;
    try {
      target = ReportTarget.parse(value, offered: _reportersTaken);
    } on FormatException catch (exception) {
      usageException(exception.message);
    }
    final reporter = target.reporter;
    if (!_reportersTaken.contains(reporter)) {
      final onlyMetrics = metricReportReporters.contains(reporter)
          ? ' The reporter `$reporter` writes the metric report only: '
                '`assay metrics --reporter $reporter:<file>`.'
          : '';
      usageException(
        '`$name` does not write with the reporter `$reporter`. '
        "Its reporters are: ${_reportersTaken.join(', ')}.$onlyMetrics",
      );
    }
    return target;
  }

  /// What the command is run with.
  final CommandEnvironment environment;

  @override
  void printUsage() => environment.out.writeln(usage);

  /// The style of what the command writes to standard output for a person
  /// to read: the one the `--color` option asks for.
  ConsoleStyle get style => ConsoleStyle.of(
    ColourChoice.named(
      argResults?.option(_colourOption) ?? ColourChoice.auto.name,
    ),
    outIsTerminal: environment.outIsTerminal,
    noColour: environment.noColour,
  );

  /// What the command draws on standard output for a person to read: in
  /// its [style], as wide as the terminal that standard output is, within
  /// bounds, and as wide as a page that goes elsewhere where it is none.
  ConsolePage get page =>
      ConsolePage.of(style, terminalColumns: environment.terminalColumns);

  /// The console reporter of standard output: drawn on its [page].
  ConsoleReporter get consoleReporter {
    final page = this.page;
    return ConsoleReporter(style: page.style, width: page.width);
  }

  /// Whether the program and [project] have the same version of assay.
  /// When they differ, one line on standard error says so; nothing else
  /// changes, and the exit code of the command stays its own.
  VersionAgreement versionAgreementWith(Project project) {
    final agreement = VersionAgreement(
      project: project.resolvedAssayLintsVersion,
    );
    if (agreement.warning case final warning?) environment.err.writeln(warning);
    return agreement;
  }

  /// Whether assay's engine, the one engine of this command, is responsible
  /// for the rule named [rule]: it is for the rules the program judges
  /// with, switched on or not. An entry of the baseline for any other rule,
  /// such as an SDK lint, is not this command's to remove.
  bool ownEngineJudges(String rule) => environment.rules.find(rule) != null;

  /// Reads [file], the baseline file of the project.
  ///
  /// The baseline is `null` for a project without a baseline file. A file
  /// that cannot be read is a configuration error, which is returned and
  /// not thrown: with it nothing is judged, and the file is never taken for
  /// an empty baseline.
  ({Baseline? baseline, List<ResultConfigurationError> errors}) readBaseline(
    BaselineFile file,
  ) => file.readOrError();

  /// Runs the checks that the arguments of the command name, or every one
  /// of them where they name none, through [run] on the project of the
  /// working directory, and writes the result with the reporters asked for.
  ///
  /// [names] are the checks that can run, each a [kind] of check, such as
  /// `cross-file check`: a name that is not one of them ends the command
  /// with a usage error.
  Future<int> runNamedChecks({
    required String kind,
    required List<String> names,
    required Future<AssayResult> Function(
      Project project,
      Configuration configuration, {
      Set<String> only,
    })
    run,
  }) async {
    final targets = reportTargets;
    final named = {...?argResults?.rest};
    for (final unknown in named.difference(names.toSet())) {
      usageException(
        'assay has no $kind named `$unknown`. The checks are: '
        "${names.join(', ')}.",
      );
    }
    final project = Project(environment.workingDirectory);
    try {
      versionAgreementWith(project);
      final result = await run(
        project,
        project.readConfiguration(environment.rules),
        only: named,
      );
      return writeReports(result, targets, project);
    } finally {
      await project.dispose();
    }
  }

  /// Writes [result] with each of [targets], the values of a `--reporter`
  /// option, and returns the exit code of the command that judged.
  ///
  /// A report with no file goes to standard output. A report file is named
  /// by a path that is absolute or relative to the root of [project]; the
  /// directories above it that do not exist are created.
  ///
  /// When a report file cannot be written all the same, the other reports
  /// are still written, standard error names the path and the cause and
  /// shows the verdict, and the exit code is the one of a program that could
  /// not run. Else it is the exit code of the verdict.
  int writeReports(
    AssayResult result,
    List<ReportTarget> targets,
    Project project,
  ) {
    final failures = <String>[];
    for (final target in targets) {
      final report = target.reporterFor(page: page).report(result);
      final file = target.file;
      if (file == null) {
        environment.out.writeAsItIs(report);
        continue;
      }
      try {
        File(project.absolutePath(file))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(report);
      } on FileSystemException catch (exception) {
        failures.add(
          'assay could not write the report to `$file`: '
          '${fileErrorText(exception)}.',
        );
      }
    }
    if (failures.isEmpty) return ExitCodes.of(result);
    failures.forEach(environment.err.writeln);
    environment.err.writeln(const ConsoleReporter().verdict(result));
    return ExitCodes.couldNotRun;
  }

  /// The exit code of a command that wrote the reports of [result] and
  /// was given [exitCode] by [writeReports], and that then met [failures],
  /// each a line to tell the person, such as a snapshot that could not be
  /// written: [exitCode] where there is none, and else the one of a
  /// program that could not run, with the failures on standard error and
  /// the verdict after them, unless a report file that could not be
  /// written has shown it.
  int endedWith(List<String> failures, AssayResult result, int exitCode) {
    if (failures.isEmpty) return exitCode;
    failures.forEach(environment.err.writeln);
    if (exitCode != ExitCodes.couldNotRun) {
      environment.err.writeln(const ConsoleReporter().verdict(result));
    }
    return ExitCodes.couldNotRun;
  }
}
