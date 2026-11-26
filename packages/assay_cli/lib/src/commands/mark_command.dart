import 'dart:io';

import 'package:assay_cli/src/baseline/baseline.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/mark/configuration_mark.dart';
import 'package:assay_cli/src/mark/cross_file_mark.dart';
import 'package:assay_cli/src/mark/mark_file.dart';
import 'package:assay_cli/src/mark/project_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/project_files/shipped_files.dart';

/// `mark --out <file> [--cross-file]`: writes the mark of the project, its
/// state now, to a file, so that a later judgement of what changed since
/// can be read against it: the commit that is checked out, the Dart files
/// git ignores, the shipped files git ignores with a digest of each, the
/// baseline file and the options files as they are, and
/// with `--cross-file` the whole-project results that stand: those of the
/// cross-file and of the project-file checks.
///
/// The mark is written whatever the configuration says, as the options
/// files are: a configuration in error is told on standard error and
/// fails nothing. The command exits with 0 when the mark is written, with
/// the code of a usage error when it is used wrongly, and with the code of
/// a program that could not run when git does not say which files it
/// ignores or the file cannot be written.
final class MarkCommand extends AssayCommand {
  /// Creates the command.
  MarkCommand(super.environment) {
    argParser
      ..addOption(
        _outOption,
        valueHelp: 'file',
        help:
            'The file to write the mark to, by a path absolute or relative '
            'to the project root. Required.',
      )
      ..addFlag(
        _crossFileFlag,
        negatable: false,
        help:
            'Run the cross-file and the project-file checks on the whole '
            'project and keep the results that stand now in the mark.',
      );
  }

  /// The name of the command.
  static const commandName = 'mark';

  static const _outOption = 'out';

  static const _crossFileFlag = 'cross-file';

  @override
  String get name => commandName;

  @override
  String get description =>
      'Writes the state of the project now to a file, for a later '
      'judgement of what changed since.\n'
      '\n'
      'The mark holds the commit that is checked out, the Dart files git '
      'ignores, the baseline file and the options files as they are, and '
      'with --cross-file the results of the cross-file and the '
      'project-file checks that stand. '
      "Its format is assay's own: keep the file and hand its path back to "
      'assay, and read nothing in it.\n'
      '\n'
      'Before a piece of work, by hand:\n'
      '  assay mark --out .dart_tool/assay/mark.json';

  @override
  String get invocation =>
      '$programName $name --$_outOption <file> '
      '[--$_crossFileFlag]';

  @override
  Future<int> run() async {
    final arguments = argResults;
    if (arguments?.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    final out = arguments?.option(_outOption);
    if (out == null || out.isEmpty) {
      usageException('`$name` needs `--$_outOption <file>`.');
    }
    final project = Project(environment.workingDirectory);
    try {
      return await _mark(
        project,
        out,
        crossFile: arguments?.flag(_crossFileFlag) ?? false,
      );
    } finally {
      await project.dispose();
    }
  }

  /// Takes the mark of [project], with the mark of the whole-project
  /// results where [crossFile] asks for it, writes it to the file [out],
  /// and returns the exit code.
  Future<int> _mark(
    Project project,
    String out, {
    required bool crossFile,
  }) async {
    final rules = environment.rules;
    final configuration = project.readConfiguration(rules);
    if (configuration.hasErrors) {
      environment.err.writeln(
        'The configuration is in error; `assay config` shows where. The '
        'mark holds the options files as they are.',
      );
    }
    final ProjectMark mark;
    try {
      mark = ProjectMark.taken(
        project.root,
        MarkMeans(
          configurationMark: () => ConfigurationMark.taken(project, rules),
          crossFileMark: crossFile
              ? await WholeProjectPass.standingIn(project, rules)
              : null,
          isSource: () => project.sourceUnder(configuration),
          shippedFiles: ShippedFiles.areJudgedUnder(configuration)
              ? () => ShippedFiles.readPathsOf(project)
              : null,
          git: environment.git,
          onUnreadableBaseline: _tellUnreadable,
        ),
      );
    } on GitFailure catch (failure) {
      environment.err.writeln('assay could not take the mark: $failure');
      return ExitCodes.couldNotRun;
    }
    return _write(mark, out, project);
  }

  /// Writes [mark] to the file [out] of [project], says so, and returns
  /// the exit code.
  int _write(ProjectMark mark, String out, Project project) {
    try {
      MarkFile(
        project.absolutePath(out),
      ).write(mark, takenAt: environment.now());
    } on FileSystemException catch (exception) {
      environment.err.writeln(
        'assay could not write the mark to `$out`: '
        '${fileErrorText(exception)}.',
      );
      return ExitCodes.couldNotRun;
    }
    environment.out.writeln(
      'Wrote the mark of the project to `$out`: '
      '${_summaryOf(mark)}.',
    );
    return ExitCodes.pass;
  }

  void _tellUnreadable(BaselineException failure) => environment.err.writeln(
    'The mark says that the baseline is not known. ${failure.message}',
  );

  static String _summaryOf(ProjectMark mark) {
    final base = switch (mark.base) {
      null => 'no git repository',
      final base => switch (base.commit) {
        null => 'no commit yet',
        final commit => 'commit $commit',
      },
    };
    return switch (mark.crossFile) {
      null => base,
      final CrossFileMark standing =>
        '$base, ${standing.fingerprints.length} whole-project results '
            'standing',
    };
  }
}
