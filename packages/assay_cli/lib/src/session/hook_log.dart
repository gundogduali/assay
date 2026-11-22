import 'dart:io';

import 'package:path/path.dart' as p;

/// The log of the hooks of an agent that never answer: the hook at session
/// start and the hook after an edit. Each prints nothing and always lets
/// the agent go on, so a failure of its own has nowhere to go but here:
/// one line for each, with the time and the command of the hook.
final class HookLog {
  /// Creates the log of the project at the directory [projectRoot]. [now]
  /// gives the time a line is dated with: the clock's unless given.
  HookLog(String projectRoot, {DateTime Function() now = DateTime.now})
    : _file = File(p.joinAll([projectRoot, ...p.posix.split(path)])),
      _now = now;

  /// The path of the log, relative to the project root, with forward
  /// slashes. It is named after the hook that was the first to write to
  /// it.
  static const path = '.dart_tool/assay/ledger.log';

  final File _file;

  final DateTime Function() _now;

  /// Adds [message] to the log as a failure of the hook whose command is
  /// [hook], on one line, with the time. A log that cannot be written is
  /// done without.
  void add(String hook, String message) {
    final time = _now().toUtc().toIso8601String();
    final line = message.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ');
    try {
      _file
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('$time $hook: $line\n', mode: FileMode.append);
    } on FileSystemException {
      return;
    }
  }
}
