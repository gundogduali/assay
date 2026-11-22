import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:assay_cli/src/result/result.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:assay_cli/src/result/result_violation.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';

/// The state the agent of a session was last blocked in: one digest of the
/// change under judgement and of everything that made the gate fail.
///
/// The gate blocks an agent once in a state. When it fails at turn end in
/// the state the agent was last blocked in, the agent has changed nothing
/// since it was told what fails, and telling it again changes nothing
/// either: the agent is released, and the person is told. Two states are
/// the same when their digests are equal, and only then.
///
/// The digest covers two things. The change under judgement: the path of
/// every changed file with the digest of what the file holds, and the path
/// of every file the change deleted. And what made the gate fail: the
/// failure reasons, the configuration errors, the compile errors of the
/// changed files that are not judged, the blocking violations by their
/// fingerprints and their places, and the entries the change added to the
/// baseline by their fingerprints and their growth records. An edit to a
/// changed file, a file more or less in the change and a difference in
/// what fails each give another digest: so does another entry added to the
/// baseline, also where the baseline file is no changed file, as in a
/// project in no repository when a shell command wrote it.
///
/// A configuration change is not covered as such: it is listed and fails
/// nothing, so it is nothing the agent is held for. The options file is
/// covered like every changed file, by what it holds, and what a
/// configuration change does to what fails is covered by what fails. A
/// configuration in error fails the gate, and is covered by its errors.
///
/// It is one entry of the per-session store, which holds the state of the
/// last block only: a block in another state takes its place, and a gate
/// that passes forgets it.
@immutable
final class BlockedState {
  const BlockedState._(this.digest);

  /// The state of a block with [result], a result of the gate that fails,
  /// in a change of [changedFiles] that deleted [deletedFiles].
  ///
  /// [changedFiles] holds, by the path of each changed file relative to
  /// the project root, the digest of what the file holds now, and
  /// [deletedFiles] the paths of the files the change took away. Neither
  /// is read in any order.
  ///
  /// Throws an [ArgumentError] when [result] is not a result of the gate.
  factory BlockedState.failing(
    AssayResult result, {
    required Map<String, String> changedFiles,
    required Iterable<String> deletedFiles,
  }) {
    final gate =
        result.gate ??
        (throw ArgumentError.value(
          result,
          'result',
          'The result is not one of the gate.',
        ));
    // Every part is a JSON value, so that no text in one part can be taken
    // for the end of it, and each list is in an order of its own making.
    final form = jsonEncode({
      'form': _form,
      'changedFiles': _sorted([
        for (final MapEntry(key: path, value: content) in changedFiles.entries)
          [path, content],
      ]),
      'deletedFiles': _sorted(deletedFiles),
      ..._whatFails(result, gate),
    });
    return BlockedState._('${sha256.convert(utf8.encode(form))}');
  }

  /// What made the gate fail with [result], whose details as a result of
  /// the gate are [gate], each part by its name in the form the digest is
  /// made of.
  static Map<String, List<String>> _whatFails(
    AssayResult result,
    GateDetails gate,
  ) => {
    'failedBecause': _sorted([
      for (final reason in gate.failedBecause) reason.key,
    ]),
    'configurationErrors': _sorted([
      for (final error in result.configuration.errors)
        [error.file, error.key, error.message],
    ]),
    'compileErrors': _sorted(_compileErrorsOf(result)),
    'blockingViolations': _sorted(_blockingViolationsOf(result)),
    'baselineGrowth': _sorted([
      for (final entry in gate.baselineGrowth)
        [entry.fingerprint.published, entry.addedIn],
    ]),
  };

  /// The compile errors of the changed files of [result] that are not
  /// judged.
  static List<List<Object>> _compileErrorsOf(AssayResult result) {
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

  /// The blocking violations of [result], each by its fingerprint and its
  /// place.
  static List<List<Object>> _blockingViolationsOf(AssayResult result) => [
    for (final violation in result.violations)
      if (violation.tier == Tier.blocking &&
          violation.source != ViolationSource.crossFile)
        [
          violation.fingerprint.published,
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

  static List<int> _placeOf(ViolationRange range) => [
    range.startLine,
    range.startColumn,
    range.endLine,
    range.endColumn,
  ];

  /// [items], each a JSON value, in the order of their JSON texts.
  static List<String> _sorted(Iterable<Object?> items) =>
      items.map(jsonEncode).toList()..sort();

  @override
  bool operator ==(Object other) =>
      other is BlockedState && other.digest == digest;

  @override
  int get hashCode => digest.hashCode;

  @override
  String toString() => 'BlockedState($digest)';
}
