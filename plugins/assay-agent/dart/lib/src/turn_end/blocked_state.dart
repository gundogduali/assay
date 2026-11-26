import 'dart:convert';

import 'package:assay_agent/src/result/gate_result.dart';
import 'package:assay_agent/src/result/result_items.dart';
import 'package:assay_agent/src/result/result_kinds.dart';
import 'package:assay_agent/src/session/session_store.dart';
import 'package:assay_agent/src/sha256.dart';

/// The state the agent of a session was last blocked in: one digest of the
/// change under judgement and of everything that made the gate fail.
///
/// The gate blocks an agent once in a state. When it fails at turn end in
/// the state the agent was last blocked in, the agent has changed nothing
/// since it was told what fails, and telling it again changes nothing
/// either: the agent is released, and the person is told. Two states are
/// the same when their [digest]s are equal, and only then.
///
/// The digest covers two things. The change under judgement: the path of
/// every changed file with the digest of what the file holds, and the path
/// of every file the change deleted. And what made the gate fail: the
/// failure reasons, the configuration errors, the compile errors of the
/// changed files that are not judged, the blocking violations of the rules
/// by their fingerprints and their places, and the entries the change added
/// to the baseline by their fingerprints and their growth records. An edit
/// to a changed file, a file more or less in the change and a difference in
/// what fails each give another digest.
///
/// A configuration change is not covered as such: it fails nothing. The
/// options file is covered like every changed file, by what it holds. Nor
/// is a new suppression or a new coverage-ignore comment, which blocks
/// where the gate passes: it is in a changed file, which is covered by what
/// it holds, so that a block for one alone has a state too, and adding,
/// editing or deleting one gives another. The form stays the same for
/// them.
///
/// The digest is made from the JSON result of the gate, in the form the
/// gate of assay's command-line program made it from the same result
/// before the agent part moved into the plugin, so a digest is the same
/// for the same state whichever of the two made it.
///
/// It is one entry of the per-session store, which holds the state of the
/// last block only: a block in another state takes its place, and a gate
/// that passes forgets it.
final class BlockedState {
  const BlockedState._(this.digest);

  /// The state of a block with [result], a result of the gate that fails or
  /// whose change holds a new suppression or a new coverage-ignore comment;
  /// `null` where it cannot be said what the change holds: the result names
  /// no change, or a changed file whose content is not known. There is then
  /// no state to compare, and the gate blocks.
  static BlockedState? blocking(GateResult result) {
    final change = result.change;
    if (change == null) return null;
    final changedFiles = <List<String>>[];
    for (final file in change.files) {
      final digest = file.sha256;
      if (digest == null) return null;
      changedFiles.add([file.path, digest]);
    }
    // Every part is a JSON value, so that no text in one part can be taken
    // for the end of it, and each list is in an order of its own making.
    final form = jsonEncode({
      'form': _form,
      'changedFiles': _sorted(changedFiles),
      'deletedFiles': _sorted(change.deleted),
      ..._whatFails(result),
    });
    return BlockedState._(sha256Hex(utf8.encode(form)));
  }

  /// What made the gate fail with [result], each part by its name in the
  /// form the digest is made of.
  static Map<String, List<String>> _whatFails(GateResult result) => {
    'failedBecause': _sorted([
      for (final reason in result.failedBecause) reason.key,
    ]),
    'configurationErrors': _sorted([
      for (final error in result.configurationErrors)
        [error.file, error.key, error.message],
    ]),
    'compileErrors': _sorted(_compileErrorsOf(result)),
    'blockingViolations': _sorted(_blockingViolationsOf(result)),
    'baselineGrowth': _sorted([
      for (final entry in result.baselineGrowth)
        [entry.fingerprint, entry.addedIn],
    ]),
  };

  /// The compile errors of the changed files of [result] that are not
  /// judged.
  static List<List<Object>> _compileErrorsOf(GateResult result) {
    final notJudged = {
      for (final file in result.files)
        if (file.status == FileStatus.notJudged && file.changed) file.path,
    };
    return [
      for (final error in result.compileErrors)
        if (notJudged.contains(error.file))
          [error.file, ..._placeOf(error.range), error.code, error.message],
    ];
  }

  /// The blocking violations of the rules in [result], each by its
  /// fingerprint and its place. The whole-project results, of the
  /// cross-file and the project-file checks, are not among them.
  static List<List<Object>> _blockingViolationsOf(GateResult result) => [
    for (final violation in result.violations)
      if (violation.tier == Tier.blocking && !violation.source.isWholeProject)
        [
          violation.fingerprint,
          violation.rule,
          violation.file,
          ..._placeOf(violation.range),
        ],
  ];

  /// The state the per-session store keeps in [state], the state of a
  /// session, or `null`: the agent of the session was not blocked yet, or
  /// the gate has passed since.
  ///
  /// An entry that is no digest is no state either. The gate then blocks,
  /// as it does for a session that was not blocked yet, and never releases
  /// an agent on an entry it cannot read.
  static BlockedState? of(SessionState state) => switch (state[entry]) {
    final String digest when _digest.hasMatch(digest) => BlockedState._(digest),
    _ => null,
  };

  /// [state], the state of a session in the per-session store, without the
  /// state its agent was last blocked in: what a gate run stores that does
  /// not block. It is [state] itself where there is none to forget.
  static SessionState forgottenIn(SessionState state) =>
      state[entry] == null ? state : state.withEntry(entry, null);

  /// The name of the entry of the per-session store that holds the state.
  static const entry = 'blockedState';

  /// The name and the version of the form the digest is made of. A digest
  /// of another form is never equal to one of this.
  static const _form = 'assay.blocked_state/2';

  static final _digest = RegExp(r'^[0-9a-f]{64}$');

  /// The SHA-256 digest of the state, in hexadecimal, 64 characters long.
  final String digest;

  /// [state], the state of a session in the per-session store, with this
  /// state as the one its agent was last blocked in.
  ///
  /// It is what a gate run hands to [SessionStore.update].
  SessionState storedIn(SessionState state) => state.withEntry(entry, digest);

  static List<int> _placeOf(ResultRange range) => [
    range.startLine,
    range.startColumn,
    range.endLine,
    range.endColumn,
  ];

  /// [items], each a JSON value, in the order of their JSON texts.
  static List<String> _sorted(Iterable<Object?> items) =>
      items.map(jsonEncode).toList()..sort();

  @override
  String toString() => 'BlockedState($digest)';
}
