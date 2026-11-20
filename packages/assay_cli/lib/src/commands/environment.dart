import 'package:assay/assay.dart';

/// What a command is run with: where it runs, where it writes and the rules
/// it judges with.
final class CommandEnvironment {
  /// Creates the environment of one run of the command-line program.
  const CommandEnvironment({
    required this.workingDirectory,
    required this.out,
    required this.err,
    required this.outIsTerminal,
    required this.rules,
  });

  /// The directory the command runs in: the project root.
  final String workingDirectory;

  /// Standard output.
  final StringSink out;

  /// Standard error.
  final StringSink err;

  /// Whether standard output is a terminal that shows colour.
  final bool outIsTerminal;

  /// The rules the commands judge with.
  final RuleRegistry rules;
}
