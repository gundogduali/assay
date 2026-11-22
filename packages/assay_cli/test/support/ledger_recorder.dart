/// A program that runs `ledger record` as the hook after an edit runs it,
/// for the test of hook calls that run at the same time:
///
///     dart test/support/ledger_recorder.dart <root> <ready> <go>
///
/// It creates the file `<ready>` when it runs, waits for the file `<go>`,
/// and then runs the command in the project at `<root>`, with the hook
/// input it is given on standard input.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';

Future<void> main(List<String> arguments) async {
  final [root, ready, go] = arguments;
  File(ready).createSync();
  while (!File(go).existsSync()) {
    sleep(const Duration(milliseconds: 2));
  }
  exitCode = await runAssay([
    'ledger',
    'record',
    '--agent',
    'claude-code',
  ], CommandEnvironment(workingDirectory: root, out: stdout, err: stderr));
}
