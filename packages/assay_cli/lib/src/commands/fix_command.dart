import 'package:args/args.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/commands/fix_report.dart';
import 'package:assay_cli/src/fix/fix_plan.dart';
import 'package:assay_cli/src/fix/fix_writing.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_reporter.dart';

/// `fix [paths…]`: applies every available fix in the project, or in the
/// given paths, through assay's engine.
///
/// The fixes are for the violations `check` reports, so a violation that a
/// suppression hides, a file that is excluded and a file that does not
/// compile are never touched. Each file is written once, with all its
/// fixes, in one step; a file that changed on disk after it was judged is
/// not written, and a file that does not compile after its fixes is put
/// back as it was. Two fixes that overlap are never both applied: the
/// second is left for the next run, and the output says so.
///
/// With `--dry-run` it prints every edit it would make, by file and place,
/// and writes nothing. `--rule`, repeatable, limits it to the fixes of the
/// rules it names; a name of no rule, and the name of a rule without a fix,
/// is a usage error.
///
/// It never touches the baseline file. A violation the baseline knows is
/// fixed like any other, and its entry goes from the baseline the next time
/// `check`, `gate --scope project` or `baseline update` runs, as an entry
/// that no longer matches always goes.
///
/// It exits with 0 when it could run, also where it left a file as it was,
/// and with 2 on a configuration or usage error. Where a file could not be
/// written, or a file was written and standard output is closed, so that
/// nobody was told, it exits with the code of a program that could not
/// run.
final class FixCommand extends AssayCommand {
  /// Creates the command.
  FixCommand(super.environment) {
    argParser
      ..addFlag(
        _dryRunFlag,
        negatable: false,
        help: 'Print every edit the fixes would make, and write nothing.',
      )
      ..addMultiOption(
        _ruleOption,
        valueHelp: 'rule',
        help:
            'Apply only the fixes of this rule. Repeatable. The rules with a '
            'fix are: ${_rulesWithFix.join(', ')}.',
        splitCommas: false,
      );
  }

  static const _dryRunFlag = 'dry-run';
  static const _ruleOption = 'rule';

  @override
  String get name => 'fix';

  @override
  String get description =>
      'Applies every available fix in the project, or in the given paths.';

  @override
  String get invocation => '${runner?.executableName} $name [paths…]';

  /// The names of the rules the program judges with that have a fix.
  List<String> get _rulesWithFix => [
    for (final rule in environment.rules.rules)
      if (rule.fix != null) rule.name,
  ];

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments == null) throw StateError('The command has no arguments.');
    final fixedRules = _fixedRules(arguments);
    final project = Project(environment.workingDirectory);
    try {
      final paths = [for (final path in arguments.rest) _pathOf(path, project)];
      versionAgreementWith(project);
      final configuration = project.readConfiguration(environment.rules);
      final plan = await Fixer(
        rules: environment.rules,
      ).plan(project, configuration, paths: paths, fixedRules: fixedRules);
      if (plan.judged.configuration.errors.isNotEmpty) {
        environment.out.writeln(
          ConsoleReporter(style: style).report(plan.judged),
        );
        return ExitCodes.configurationOrUsageError;
      }
      final report = FixReport(style);
      if (arguments.flag(_dryRunFlag)) {
        environment.out.writeln(report.dryRun(plan));
        return ExitCodes.pass;
      }
      final written = await writeFixes(
        plan,
        project,
        configuration,
        environment.rules,
      );
      environment.out.writeln(report.run(plan, written));
      return await _exitCodeOf(written);
    } finally {
      await project.dispose();
    }
  }

  /// The names of the rules whose fixes the run is limited to, or `null`
  /// when [arguments] name none. A name of no rule, and a rule without a
  /// fix, end the command with a usage error.
  Set<String>? _fixedRules(ArgResults arguments) {
    final named = arguments.multiOption(_ruleOption);
    if (named.isEmpty) return null;
    final withFix = _rulesWithFix;
    for (final name in named) {
      if (withFix.contains(name)) continue;
      final rule = environment.rules.find(name);
      usageException(
        '${rule == null ? 'There is no rule named `$name`' : 'The rule `$name` has no fix'}. '
        'The rules with a fix are: ${withFix.join(', ')}.',
      );
    }
    return named.toSet();
  }

  /// The exit code of a run that did with each file what [written] says
  /// and has printed it.
  Future<int> _exitCodeOf(List<WrittenFile> written) async {
    final changed = [
      for (final file in written)
        if (file.outcome == FileOutcome.written ||
            file.outcome == FileOutcome.brokenByFix)
          '`${file.fixes.file}`',
    ];
    if (changed.isNotEmpty && !await environment.out.delivered()) {
      environment.err.writeln(
        'assay $name: ${changed.join(', ')} changed, and that could not be '
        'reported: standard output is closed.',
      );
      return ExitCodes.couldNotRun;
    }
    return written.any((file) => file.outcome == FileOutcome.notWritten)
        ? ExitCodes.couldNotRun
        : ExitCodes.pass;
  }

  /// The absolute path of [path], a path the command was given.
  String _pathOf(String path, Project project) {
    final absolute = project.absolutePath(path);
    if (!project.contains(absolute)) {
      usageException('The path `$path` is outside the project.');
    }
    if (!project.exists(absolute)) {
      usageException('There is no file or directory at `$path`.');
    }
    return absolute;
  }
}
