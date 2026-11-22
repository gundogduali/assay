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

  /// The command of the hook at session start, as the log names it.
  static const sessionStart = 'session start';

  /// The command of the hook after an edit, as the log names it.
  static const afterEdit = 'ledger record';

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

  /// How many failures of the hook whose command is [hook] the log holds
  /// that are dated [since] or later. None where there is no log, or where
  /// it cannot be read; a line that is none of the log's own counts for
  /// nothing.
  int failuresOf(String hook, {required DateTime since}) {
    final List<String> lines;
    try {
      lines = _file.readAsLinesSync();
    } on FileSystemException {
      return 0;
    }
    var failures = 0;
    for (final line in lines) {
      final space = line.indexOf(' ');
      if (space < 0 || !line.startsWith('$hook: ', space + 1)) continue;
      final at = DateTime.tryParse(line.substring(0, space));
      if (at != null && !at.isBefore(since)) failures++;
    }
    return failures;
  }
}
