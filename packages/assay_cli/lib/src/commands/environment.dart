import 'package:assay/assay.dart';

/// What a command is run with: where it runs, where it writes, the rules it
/// judges with and its clock.
final class CommandEnvironment {
  /// Creates the environment of one run of the command-line program.
  const CommandEnvironment({
    required this.workingDirectory,
    required this.out,
    required this.err,
    required this.outIsTerminal,
    required this.noColour,
    required this.rules,
    this.now = DateTime.now,
  });

  /// The directory the command runs in: the project root.
  final String workingDirectory;

  /// Standard output.
  final StringSink out;

  /// Standard error.
  final StringSink err;

  /// Whether standard output is a terminal that shows colour.
  final bool outIsTerminal;

  /// Whether the person asked every program for no colour, through the
  /// environment variable `NO_COLOR`.
  final bool noColour;

  /// The rules the commands judge with.
  final RuleRegistry rules;

  /// The moment a command takes for now: what a growth record of the
  /// baseline is dated with.
  final DateTime Function() now;
}
