import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/src/assay_program/assay_run.dart';
import 'package:assay_agent/src/result/gate_result.dart';
import 'package:assay_agent/src/session/session_store.dart';

/// What `assay version --json` said of the program assay: whether the
/// plugin can use it.
sealed class AssayCheck {
  const AssayCheck();
}

/// The program writes the result schema the plugin reads.
final class UsableAssay extends AssayCheck {
  /// Creates the check of the program that [command] runs, of [version].
  UsableAssay(List<String> command, {required this.version})
    : command = List.unmodifiable(command);

  /// The program and the arguments that come before assay's own.
  final List<String> command;

  /// The version the program names.
  final String version;
}

/// The program cannot be used: it does not write the result schema the
/// plugin reads, or it does not say which schemas it writes.
final class UnusableAssay extends AssayCheck {
  /// Creates the check of a program that cannot be used, for [reason].
  const UnusableAssay(this.reason);

  /// Why, in a sentence or two.
  final String reason;
}

/// The program could not be started.
final class AssayNotStartable extends AssayCheck {
  /// Creates the check of a program that could not be started, for
  /// [reason].
  const AssayNotStartable(this.reason);

  /// Why, as the operating system said it.
  final String reason;
}

/// Runs `assay version --json` with [command], the program assay with the
/// arguments that come before its own, and says whether the plugin can
/// use the program: whether among the result schemas it names is the one
/// the plugin reads, [GateResult.schema].
///
/// A program that ends with another exit code than 0 or writes no such
/// object does not say which schemas it writes, as a version of assay
/// before `version --json` does not, and cannot be used. The object is
/// the last line of what the program writes: an assay that was activated
/// from a path is started through `dart pub global run`, which writes at
/// every start that it resolved the packages, on standard output, before
/// the program writes anything.
///
/// Throws an [AssayRunEnded] where the plugin is asked to end while the
/// program runs, so that nothing is concluded of a check that did not
/// finish.
Future<AssayCheck> checkAssay(List<String> command) async {
  final AssayRunEnd run;
  try {
    run = await runAssay(command, const ['version', '--json']);
  } on ProcessException catch (exception) {
    return AssayNotStartable(
      '`${command.first}` could not be started: ${exception.message}',
    );
  }
  if (run.endedBy case final signal?) throw AssayRunEnded(signal);
  final shown = '`${command.join(' ')} version --json`';
  if (run.exitCode != 0) {
    return UnusableAssay(
      '$shown ended with exit code ${run.exitCode}, so the program does '
      'not say which result schemas it writes; the agent plugin reads '
      '`${GateResult.schema}`.',
    );
  }
  return _checked(command, run.output, shown);
}

AssayCheck _checked(List<String> command, String said, String shown) {
  final lines = const LineSplitter().convert(said.trim());
  Object? json;
  try {
    json = jsonDecode(lines.lastOrNull ?? '');
  } on FormatException {
    json = null;
  }
  return switch (json) {
    {
      'version': final String version,
      'resultSchemas': final List<Object?> schemas,
    }
        when schemas.contains(GateResult.schema) =>
      UsableAssay(command, version: version),
    {
      'version': final String version,
      'resultSchemas': final List<Object?> schemas,
    } =>
      UnusableAssay(
        'assay $version writes the result schemas '
        '${schemas.map((schema) => '`$schema`').join(', ')}, and the agent '
        'plugin reads `${GateResult.schema}`.',
      ),
    _ => UnusableAssay(
      '$shown wrote no object that names the result schemas the program '
      'writes; the agent plugin reads `${GateResult.schema}`.',
    ),
  };
}

/// The check of the program assay that [command] runs for the session
/// [session] of the project at [projectRoot]: made once in a session with
/// [check], and kept in the per-session store, so that every later hook
/// of the session takes it from there. A check of another command is made
/// again, as where the setting of the plugin changed.
///
/// A program that could not be started is not kept: it is looked for
/// again at the next hook.
///
/// Throws a [SessionStoreException] when the state of the session cannot
/// be read.
Future<AssayCheck> checkAssayOnce({
  required String projectRoot,
  required String session,
  required List<String> command,
  Future<AssayCheck> Function(List<String> command) check = checkAssay,
}) async {
  final store = SessionStore(projectRoot);
  if (_kept(store.read(session), command) case final kept?) return kept;
  final checked = await check(command);
  final entry = switch (checked) {
    UsableAssay(:final version) => {'version': version},
    UnusableAssay(:final reason) => {'unusable': reason},
    AssayNotStartable() => null,
  };
  if (entry != null) {
    store.update(
      session,
      (state) => state.withEntry(_entry, {'command': command, ...entry}),
    );
  }
  return checked;
}

/// The name of the entry of the per-session store that holds the check.
const _entry = 'assay';

/// The check that [state] holds of [command], or `null` where it holds
/// none of it.
AssayCheck? _kept(SessionState state, List<String> command) =>
    switch (state[_entry]) {
      {'command': final List<Object?> kept, 'version': final String version}
          when _same(kept, command) =>
        UsableAssay(command, version: version),
      {'command': final List<Object?> kept, 'unusable': final String reason}
          when _same(kept, command) =>
        UnusableAssay(reason),
      _ => null,
    };

bool _same(List<Object?> kept, List<String> command) =>
    kept.length == command.length &&
    [
      for (final (index, word) in command.indexed) kept[index] == word,
    ].every((same) => same);
