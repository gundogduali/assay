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
/// that passes forgets it, as a block with no state does. [AgentHold] says
/// whether a turn end holds the agent by it.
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

/// Why a turn end whose message blocks releases the agent all the same.
enum Release {
  /// The gate blocks in the state the agent was last blocked in: it has
  /// changed nothing since it was told what fails.
  sameState,

  /// The gate blocks with no state to compare, and the agent was held at as
  /// many turn ends in a row with no state as its agent allows.
  noStateInARow,
}

/// What the per-session store keeps of how the agent of a session was held
/// at the turn ends before, as the turn end that comes reads it: the state
/// the agent was last blocked in, whether a block in it can release the
/// agent, and how many turn ends in a row held it with no state to compare.
///
/// Where the agent says whether a block already continued the turn that
/// ends, the first turn end of a turn, which the person's prompt started,
/// starts the count of the blocks with no state again, so that the bound
/// holds the agent so long in one turn. And where the last turn end held
/// the agent in a state and no turn end of the turn it was to continue
/// followed, as where another hook ended that turn, the agent may not have
/// been handed the message, and the first turn end of a later turn in that
/// state holds it once more. Where the agent does not say, the count goes
/// on across turns and a block in the same state releases the agent.
final class KeptHold {
  const KeptHold._({
    required this.blocked,
    required this.sameStateReleases,
    required this.withoutStateInARow,
    required this.tellsTurns,
  });

  /// What [state], the state of a session in the per-session store, keeps
  /// for a turn end in a turn that a block already continued as
  /// [continued] says: `false` at the first turn end of a turn, and `null`
  /// where the agent does not say.
  factory KeptHold.of(SessionState state, {bool? continued}) {
    final startsTurn = continued == false;
    return KeptHold._(
      blocked: BlockedState.of(state),
      sameStateReleases: !startsTurn || state[AgentHold.heldEntry] != true,
      withoutStateInARow: startsTurn ? 0 : AgentHold._countIn(state),
      tellsTurns: continued != null,
    );
  }

  /// The state the agent was last blocked in, or `null`.
  final BlockedState? blocked;

  /// Whether a block in [blocked] releases the agent.
  final bool sameStateReleases;

  /// At how many turn ends in a row before, of this turn where the agent
  /// says what its turns are, the agent was held with no state to compare.
  final int withoutStateInARow;

  /// Whether the agent says whether a block continued the turn that ends.
  final bool tellsTurns;
}

/// Whether the turn end of a session holds its agent, and what the session
/// keeps of it for the turn ends after it.
///
/// A message that blocks holds the agent once in a state: in the state it
/// was last blocked in, it is released, but where [KeptHold] says that the
/// block may not have reached it. Where there is no state to compare, the
/// turn end cannot tell whether the agent changed anything, and holds it
/// every time, unless its agent bounds such blocks in a row: once the agent
/// was held at as many turn ends in a row with no state as the bound, every
/// turn end with no state releases it, until one passes or blocks with a
/// state, or a turn starts. A turn end that answers nothing, as one whose
/// gate could not run, records nothing, and the count goes on.
///
/// The count is an entry of the per-session store of its own, beside the
/// state of the last block, and kept only for an agent that declares a
/// bound; that a block in a state held the agent is another, kept only for
/// an agent that says whether a block continued the turn.
final class AgentHold {
  const AgentHold._({
    this.state,
    this.release,
    this.withoutStateInARow = 0,
    this.held = false,
  });

  /// The hold of the turn end of a session whose per-session store keeps
  /// [kept], where the gate found [result] and the message [blocks] or
  /// not, for an agent that allows [bound] blocks in a row with no state to
  /// compare, or that bounds them itself where it is `null`.
  factory AgentHold.of(
    GateResult result,
    KeptHold kept, {
    required bool blocks,
    required int? bound,
  }) {
    if (!blocks) return const AgentHold._();
    if (BlockedState.blocking(result) case final state?) {
      final same = state.digest == kept.blocked?.digest;
      if (same && kept.sameStateReleases) {
        return AgentHold._(state: state, release: .sameState);
      }
      // Held once more in the same state, the agent is held once only.
      return AgentHold._(state: state, held: kept.tellsTurns && !same);
    }
    if (bound == null) return const AgentHold._();
    final before = kept.withoutStateInARow;
    return before < bound
        ? AgentHold._(withoutStateInARow: before + 1)
        : AgentHold._(release: .noStateInARow, withoutStateInARow: before);
  }

  /// The state the gate blocks in; `null` where the message does not
  /// block, or where there is no state to compare.
  final BlockedState? state;

  /// Why the agent is released; `null` where it is held, or where the
  /// message does not block.
  final Release? release;

  /// At how many turn ends in a row, this one included where it holds the
  /// agent, the agent was held with no state to compare; 0 where the
  /// message does not block, blocks with a state, or the agent declares no
  /// bound.
  final int withoutStateInARow;

  /// Whether the agent is held in a state it was not held in at the turn
  /// end before, for an agent that says whether a block continued the
  /// turn: the first turn end of a later turn in that state then holds it
  /// once more where no turn end of this turn followed.
  final bool held;

  /// The name of the entry of the per-session store that holds the count.
  static const entry = 'blocksWithoutState';

  /// The name of the entry of the per-session store that says that the
  /// last block in a state held the agent.
  static const heldEntry = 'heldInBlockedState';

  /// [state], the state of a session in the per-session store, with what
  /// this hold keeps for the turn ends after it: the state the agent is
  /// blocked in, which takes the place of the one before, or none; the
  /// count of the blocks in a row with no state, or none; and whether the
  /// block held the agent in its state.
  ///
  /// It is what a gate run hands to [SessionStore.update].
  SessionState storedIn(SessionState state) {
    final blocked =
        this.state?.storedIn(state) ?? BlockedState.forgottenIn(state);
    final counted = withoutStateInARow > 0
        ? blocked.withEntry(entry, withoutStateInARow)
        : _without(blocked, entry);
    return held
        ? counted.withEntry(heldEntry, true)
        : _without(counted, heldEntry);
  }

  /// [state] without its entry [name], or [state] itself where it has none.
  static SessionState _without(SessionState state, String name) =>
      state[name] == null ? state : state.withEntry(name, null);

  /// The count that the per-session store keeps in [state]; 0 where it
  /// keeps none, or an entry that is no count, so that the agent is never
  /// released on an entry that cannot be read.
  static int _countIn(SessionState state) => switch (state[entry]) {
    final int count when count > 0 => count,
    _ => 0,
  };

  @override
  String toString() => 'AgentHold(${release?.name}, $withoutStateInARow)';
}
