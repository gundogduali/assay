import 'dart:io';

import 'package:assay_cli/assay_cli.dart';

/// The command-line program of assay. `dart pub global activate assay_cli`
/// installs it as the command `assay`, which is run from the project root.
Future<void> main(List<String> arguments) async {
  final environment = CommandEnvironment(
    workingDirectory: Directory.current.path,
    out: stdout,
    err: stderr,
    outIsTerminal: stdout.hasTerminal && stdout.supportsAnsiEscapes,
    terminalColumns: stdout.hasTerminal ? stdout.terminalColumns : null,
    // The convention of https://no-color.org: set to anything but nothing.
    noColour: Platform.environment['NO_COLOR']?.isNotEmpty ?? false,
  );
  exitCode = await runUntilAskedToEnd(
    environment,
    () => runAssay(arguments, environment),
  );
}
