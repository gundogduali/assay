import 'dart:io';

import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/engine/engine.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/report_target.dart';
import 'package:assay_cli/src/result/result.dart';

/// `check [paths…]`: judges the project, or the given paths, with assay's
/// engine only: assay's rules, no SDK lints.
final class CheckCommand extends AssayCommand {
  /// Creates the command.
  CheckCommand(super.environment) {
    argParser.addMultiOption(
      _reporterOption,
      valueHelp: 'name[:file]',
      help:
          'The reporter to write the result with, and the file to write it '
          'to instead of standard output. Repeatable. The reporters are: '
          "${reporters.keys.join(', ')}.",
      defaultsTo: [defaultReporter],
      splitCommas: false,
    );
  }

  static const _reporterOption = 'reporter';

  @override
  String get name => 'check';

  @override
  String get description =>
      "Judges the project, or the given paths, with assay's rules.";

  @override
  String get invocation => '${runner?.executableName} $name [paths…]';

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments == null) throw StateError('The command has no arguments.');
    final targets = [
      for (final value in arguments.multiOption(_reporterOption))
        _targetOf(value),
    ];

    final project = Project(environment.workingDirectory);
    try {
      // A configuration in error is judged like any other: the engine then
      // judges nothing, and the result names the configuration errors.
      final result = await Engine(rules: environment.rules).judge(
        project,
        project.readConfiguration(environment.rules),
        paths: [for (final path in arguments.rest) _pathOf(path, project)],
        command: name,
      );
      for (final target in targets) {
        _write(result, target, project);
      }
      return ExitCodes.of(result);
    } finally {
      await project.dispose();
    }
  }

  ReportTarget _targetOf(String value) {
    try {
      return ReportTarget.parse(value);
    } on FormatException catch (exception) {
      usageException(exception.message);
    }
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

  void _write(AssayResult result, ReportTarget target, Project project) {
    final report = target
        .reporterFor(outIsTerminal: environment.outIsTerminal)
        .report(result);
    final file = target.file;
    if (file == null) {
      environment.out.write(report);
    } else {
      File(project.absolutePath(file)).writeAsStringSync(report);
    }
  }
}
