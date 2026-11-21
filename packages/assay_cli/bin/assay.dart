import 'dart:io';

import 'package:assay_cli/assay_cli.dart';

/// The command-line program of assay. `dart pub global activate assay_cli`
/// installs it as the command `assay`, which is run from the project root
///.
Future<void> main(List<String> arguments) async {
  exitCode = await runAssay(
    arguments,
    workingDirectory: Directory.current.path,
    out: stdout,
    err: stderr,
    outIsTerminal: stdout.hasTerminal && stdout.supportsAnsiEscapes,
  );
}
