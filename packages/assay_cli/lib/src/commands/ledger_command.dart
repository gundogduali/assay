import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:assay_cli/src/agent_adapters/agent_adapter.dart';
import 'package:assay_cli/src/agent_adapters/claude_code_after_edit.dart';
import 'package:assay_cli/src/commands/environment.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/ledger/file_touch.dart';
import 'package:assay_cli/src/ledger/ledger_record.dart';
import 'package:path/path.dart' as p;

/// `ledger`: the command on the session ledger, `record`.
final class LedgerCommand extends Command<int> {
  /// Creates the command.
  LedgerCommand(this._environment) {
    addSubcommand(_RecordCommand(_environment));
  }

  /// The log of the hook after an edit, relative to the project root, with
  /// forward slashes: one line for each failure of its own.
  static const log = '.dart_tool/assay/ledger.log';

  final CommandEnvironment _environment;

  @override
  String get name => 'ledger';

  @override
  String get description =>
      'Keeps the session ledger: the record of the files an AI coding '
      'agent touched in a session.';

  @override
  void printUsage() => _environment.out.writeln(usage);
}

/// `ledger record`: the lightweight hook after each edit of an agent. It
/// reads the hook input from standard input and records the touch in the
/// session ledger.
///
/// It analyses nothing and prints nothing, and once it is started as it is
/// meant to be it always ends with the exit code 0: on malformed input, for
/// a tool it does not know and for a file outside the project it records
/// nothing, and a failure of its own goes to the [LedgerCommand.log]. An
/// agent is never held up by it, and never handed a text by it.
final class _RecordCommand extends Command<int> {
  _RecordCommand(this._environment) {
    argParser.addOption(
      agentOption,
      help: 'The agent whose hook input is read from standard input.',
      valueHelp: 'agent',
      allowed: _readers.keys,
    );
  }

  /// By the name of an agent, what reads the input its hook after an edit
  /// hands over.
  static const _readers = <String, FileTouch? Function(String input)>{
    'claude-code': claudeCodeFileTouch,
  };

  final CommandEnvironment _environment;

  @override
  String get name => 'record';

  @override
  String get description =>
      'Records in the session ledger the file an agent has just edited. '
      'It is the hook after each edit: it reads the hook input from '
      'standard input, analyses nothing, prints nothing and exits with 0.';

  @override
  void printUsage() => _environment.out.writeln(usage);

  @override
  Future<int> run() async {
    final reader = _readers[argResults?.option(agentOption)];
    if (reader == null) {
      usageException('`ledger record` needs `--$agentOption`.');
    }
    if (argResults?.rest case [final first, ...]) {
      usageException(
        '`ledger record` takes no argument, and was given `$first`.',
      );
    }
    try {
      final touch = reader(await _environment.readInput());
      if (touch == null) return ExitCodes.pass;
      recordFileTouch(
        projectRoot: _environment.workingDirectory,
        touch: touch,
        now: _environment.now,
        git: _environment.git,
        onUnreadableBaseline: (failure) => _log(
          'The baseline mark of the session `${touch.session}` says that '
          'the baseline is not known. ${failure.message}',
        ),
      );
    } on FormatException catch (exception) {
      _log(exception.message);
    } on Object catch (error) {
      // Whatever fails here fails the hook alone, never the agent's edit.
      _log('$error');
    }
    return ExitCodes.pass;
  }

  /// Adds [message] to the log, on one line, with the time. A log that
  /// cannot be written is done without.
  void _log(String message) {
    final time = _environment.now().toUtc().toIso8601String();
    final line = message.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ');
    try {
      File(
          p.joinAll([
            _environment.workingDirectory,
            ...p.posix.split(LedgerCommand.log),
          ]),
        )
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          '$time ledger record: $line\n',
          mode: FileMode.append,
        );
    } on FileSystemException {
      return;
    }
  }
}
