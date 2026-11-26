import 'dart:convert';

import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/mark/mark_file.dart';
import 'package:assay_cli/src/reporters/json_reporter.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/version.dart';

/// `version`: the version of assay's command-line program, and with
/// `--json` the versions of the formats it reads and writes, for a tool
/// that calls the program to find out whether it can talk to it.
///
/// The JSON form is one object: the version of the program, the result
/// schemas its JSON reporter writes, the formats of a mark file it reads,
/// and the versions of the snapshot record that `--snapshot` writes, each
/// by its name and version. It always exits with 0.
final class VersionCommand extends AssayCommand {
  /// Creates the command.
  VersionCommand(super.environment) {
    argParser.addFlag(
      _jsonFlag,
      negatable: false,
      help:
          'Write the version, the result schemas, the formats of a mark '
          'file and the snapshot records as one JSON object.',
    );
  }

  static const _jsonFlag = 'json';

  /// The name of the command.
  static const commandName = 'version';

  @override
  String get name => commandName;

  @override
  String get description => "Shows the version of assay's program.";

  /// The versions as the JSON form gives them.
  static Map<String, Object?> get versions => {
    'version': assayVersion,
    'resultSchemas': [JsonReporter.schema],
    'markSchemas': ['${MarkFile.format}/${MarkFile.schema}'],
    'snapshotSchemas': [Snapshot.schema],
  };

  @override
  Future<int> run() async {
    if (argResults?.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    environment.out.writeln(
      argResults?.flag(_jsonFlag) ?? false
          ? jsonEncode(versions)
          : 'assay $assayVersion',
    );
    return 0;
  }
}
