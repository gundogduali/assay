import 'dart:io';

import 'package:assay_agent/src/paths.dart';
import 'package:assay_agent/src/session/files_in_use.dart';
import 'package:assay_agent/src/session/session_store.dart';

/// The log of the hooks of an agent that never answer: the hook at session
/// start and the hook after an edit. Each prints nothing and always lets
/// the agent go on, so a failure of its own has nowhere to go but here:
/// one line for each, with the time, the name of the hook and, where the
/// hook knew it, the session, by the name that stands for it in the names
/// of files (see [SessionStore.fileNameOf]).
final class HookLog {
  /// Creates the log of the project at the directory [projectRoot]. [now]
  /// gives the time a line is dated with: the clock's unless given.
  HookLog(String projectRoot, {DateTime Function() now = DateTime.now})
    : _file = File(projectPath(projectRoot, path)),
      _now = now;

  /// The path of the log, relative to the project root, with forward
  /// slashes.
  static const path = '$stateDirectory/hooks.log';

  /// The hook at session start, as the log names it.
  static const sessionStart = 'session-start';

  /// The hook after an edit, as the log names it.
  static const afterEdit = 'after-edit';

  /// The length in bytes the log is let grow to before [trim] cuts it.
  static const int maximumLength = 256 * 1024;

  /// The length in bytes [trim] cuts the log to, at most.
  static const int trimmedLength = 128 * 1024;

  final File _file;

  final DateTime Function() _now;

  /// Adds [message] to the log as a failure of the hook named
  /// [hook], on one line, with the time and, where it is given, the
  /// session [session] the hook was run for. A log that cannot be written
  /// is done without.
  void add(String hook, String message, {String? session}) {
    final time = _now().toUtc().toIso8601String();
    final line = message.replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ');
    final of = session == null ? '' : ' ${SessionStore.fileNameOf(session)}';
    try {
      _file
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('$time $hook$of: $line\n', mode: .append);
    } on FileSystemException {
      return;
    }
  }

  /// Cuts a log that has grown longer than [maximumLength] down to its
  /// newest lines, as many whole ones as [trimmedLength] holds. A log
  /// within the bound is left as it is and is not read: its length alone
  /// says so.
  ///
  /// The bound is on the length of the log and not on the age of its
  /// lines: a hook that fails at every edit fills a log within days, and
  /// the length is known without reading the log. A line that is cut is
  /// counted no longer by [failuresOf].
  ///
  /// The rest is written whole into a new file that is moved over the
  /// log, so a reader finds the log before the cut or after it. A line
  /// that a hook adds at that very moment can be lost. A log that cannot
  /// be read or written is left as it is.
  void trim() {
    try {
      if (_file.lengthSync() <= maximumLength) return;
      final log = _file.readAsBytesSync();
      const lineEnd = 0x0A;
      // The first line that begins within the length to keep.
      final cut = log.indexOf(lineEnd, log.length - trimmedLength - 1);
      final rest = cut < 0 ? const <int>[] : log.sublist(cut + 1);
      final written = File('${_file.path}.$pid.new')
        ..writeAsBytesSync(rest, flush: true);
      try {
        unlessInUse(() => written.renameSync(_file.path));
      } on FileSystemException {
        written.deleteSync();
      }
    } on FileSystemException {
      return;
    }
  }

  /// How many failures of the hook named [hook] the log holds that are
  /// dated [since] or later, where it is given, that are dated before
  /// [before], where it is given, and that name the session [session],
  /// where it is given; a failure that names no session is never one of
  /// [session]. None where there is no log, or where it cannot be read; a
  /// line that is none of the log's own counts for nothing.
  int failuresOf(
    String hook, {
    DateTime? since,
    DateTime? before,
    String? session,
  }) {
    final List<String> lines;
    try {
      lines = _file.readAsLinesSync();
    } on FileSystemException {
      return 0;
    }
    final named = session == null ? null : SessionStore.fileNameOf(session);
    var failures = 0;
    for (final line in lines) {
      if (_failureIn(line, hook) case (:final at, session: final of)
          when (since == null || !at.isBefore(since)) &&
              (before == null || at.isBefore(before)) &&
              (named == null || of == named)) {
        failures++;
      }
    }
    return failures;
  }

  /// The time and the session of the failure of the hook named [hook] that
  /// [line] holds, the session `null` where the line names none; `null`
  /// where [line] holds no failure of that hook.
  static ({DateTime at, String? session})? _failureIn(
    String line,
    String hook,
  ) {
    final space = line.indexOf(' ');
    if (space < 0 || !line.startsWith(hook, space + 1)) return null;
    final at = DateTime.tryParse(line.substring(0, space));
    if (at == null) return null;
    // What follows the name of the hook: its colon, or the session first.
    final rest = line.substring(space + 1 + hook.length);
    if (rest.startsWith(': ')) return (at: at, session: null);
    final colon = rest.indexOf(': ');
    if (!rest.startsWith(' ') || colon < 0) return null;
    final session = rest.substring(1, colon);
    return SessionStore.isFileName(session) ? (at: at, session: session) : null;
  }
}
