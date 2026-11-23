import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/commands/program_output.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/second_engine/second_engine.dart';

/// What a command is run with: where it runs, where it writes and what it
/// reads, the rules it judges with, its clock, how it runs git, the
/// environment variables it was started with and the second engine of the
/// gate.
final class CommandEnvironment {
  /// Creates the environment of one run of the command-line program in
  /// [workingDirectory], which writes to [out] and [err].
  ///
  /// Unless given, [out] is no terminal and nothing asks for no colour,
  /// the [rules] are assay's rule registry, [now] is the clock of the
  /// machine, [git] is the git on the path, [readInput] reads the standard
  /// input of the program, the [variables] are those of the program, and
  /// [secondEngine] makes the standard analysis command with its time
  /// limit.
  CommandEnvironment({
    required this.workingDirectory,
    required StringSink out,
    required StringSink err,
    this.outIsTerminal = false,
    this.noColour = false,
    RuleRegistry? rules,
    this.now = DateTime.now,
    this.git = const GitProgram(),
    this.readInput = readStandardInput,
    Map<String, String>? variables,
    SecondEngine Function(RuleRegistry rules)? secondEngine,
  }) : out = ProgramOutput(out, keeping: ConsoleStyle.ownCodes),
       err = ProgramOutput(err),
       rules = rules ?? ruleRegistry,
       variables = variables ?? Platform.environment,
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

  /// Whether the person asked every program for no colour, through the
  /// environment variable `NO_COLOR`.
  final bool noColour;

  /// The rules the commands judge with.
  final RuleRegistry rules;

  /// The moment a command takes for now: what a growth record of the
  /// baseline is dated with, and what a session is first observed at.
  final DateTime Function() now;

  /// How the commands run git.
  final GitProgram git;

  /// Reads standard input to its end, as text: what a hook of an agent
  /// hands to the command it starts.
  final Future<String> Function() readInput;

  /// The environment variables the program was started with: what says
  /// where a program is looked for.
  final Map<String, String> variables;

  /// Makes the second engine of the gate, which drops the diagnostics
  /// named like one of the rules it is given: the standard analysis
  /// command of the Dart SDK that runs assay, with the time limit of
  /// [SecondEngine.defaultTimeLimit], unless given.
  final SecondEngine Function(RuleRegistry rules) secondEngine;

  static SecondEngine _secondEngine(RuleRegistry rules) =>
      SecondEngine(rules: rules);
}

/// Standard input of the program, read to its end, as text. What is not
/// text is read as far as it is.
Future<String> readStandardInput() =>
    const Utf8Decoder(allowMalformed: true).bind(stdin).join();
