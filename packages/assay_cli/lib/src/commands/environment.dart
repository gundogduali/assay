import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/commands/program_output.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';

/// What a command is run with: where it runs and where it writes, the
/// rules it judges with, its clock, how it runs git and the second engine
/// of the gate.
final class CommandEnvironment {
  /// Creates the environment of one run of the command-line program in
  /// [workingDirectory], which writes to [out] and [err].
  ///
  /// Unless given, [out] is no terminal and nothing asks for no colour,
  /// the [rules] are assay's rule registry, [now] is the clock of the
  /// machine, [git] is the git on the path, and [secondEngine] makes the
  /// standard analysis command with its time limit.
  CommandEnvironment({
    required this.workingDirectory,
    required StringSink out,
    required StringSink err,
    this.outIsTerminal = false,
    this.terminalColumns,
    this.noColour = false,
    RuleRegistry? rules,
    this.now = DateTime.now,
    this.git = const GitProgram(),
    SecondEngine Function(RuleRegistry rules)? secondEngine,
  }) : out = ProgramOutput(out, keeping: ConsoleStyle.ownCodes),
       err = ProgramOutput(err),
       rules = rules ?? ruleRegistry,
       secondEngine = secondEngine ?? _secondEngine;

  /// The directory the command runs in: the project root.
  final String workingDirectory;

  /// Standard output. A write to it that fails, because what read it has
  /// gone, ends nothing. What is written to it is shown without a
  /// character a terminal would act on, but for the colours of the
  /// program's own; a report or an answer in a format of its own is
  /// written as it is.
  final ProgramOutput out;

  /// Standard error, which a write that fails does not end either, and
  /// which shows what is written to it in the same way.
  final ProgramOutput err;

  /// Whether standard output is a terminal that shows colour.
  final bool outIsTerminal;

  /// The columns of the terminal that standard output is, or `null` where
  /// it is none: what makes the width of the text a command writes there.
  final int? terminalColumns;

  /// Whether the person asked every program for no colour, through the
  /// environment variable `NO_COLOR`.
  final bool noColour;

  /// The rules the commands judge with.
  final RuleRegistry rules;

  /// The moment a command takes for now: what a growth record of the
  /// baseline is dated with.
  final DateTime Function() now;

  /// How the commands run git.
  final GitProgram git;

  /// Makes the second engine of the gate, which drops the diagnostics
  /// named like one of the rules it is given: the standard analysis
  /// command of the Dart SDK that runs assay, with the time limit of
  /// [SecondEngine.defaultTimeLimit], unless given.
  final SecondEngine Function(RuleRegistry rules) secondEngine;

  static SecondEngine _secondEngine(RuleRegistry rules) =>
      SecondEngine(rules: rules);
}
