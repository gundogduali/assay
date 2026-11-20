import 'dart:io';

import 'package:assay_cli/assay_cli.dart';

/// The command-line program of assay, run as `dart run assay_cli:assay`
/// from the package root.
Future<void> main(List<String> arguments) async {
  exitCode = await runAssay(
    arguments,
    workingDirectory: Directory.current.path,
    out: stdout,
    err: stderr,
    outIsTerminal: stdout.hasTerminal && stdout.supportsAnsiEscapes,
  );
}
