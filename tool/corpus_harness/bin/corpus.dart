import 'dart:io';

import 'package:corpus_harness/corpus_harness.dart';

/// The corpus harness of assay, run from the repository root as
/// `dart run corpus_harness:corpus validate` and
/// `dart run corpus_harness:corpus measure`.
Future<void> main(List<String> arguments) async {
  exitCode = await runCorpusHarness(
    arguments,
    HarnessEnvironment(
      workingDirectory: Directory.current.path,
      out: stdout,
      err: stderr,
    ),
  );
}
