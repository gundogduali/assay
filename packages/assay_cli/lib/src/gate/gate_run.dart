import 'package:assay_cli/src/gate/gate_decision.dart';
import 'package:meta/meta.dart';

/// Nothing says what the change under judgement is, so the judgement at
/// turn end has nothing to judge. It is never taken for a change without a
/// changed file: that would pass.
@immutable
final class NoChangeToJudge implements Exception {
  /// Creates the exception; [why] says what is missing, as the end of a
  /// sentence.
  const NoChangeToJudge(this.why);

  /// What is missing.
  final String why;

  @override
  String toString() => why;
}

/// A run of the gate by hand was given a session that no hook of an agent
/// has observed. It is never taken for a session without a changed file:
/// that would pass.
@immutable
final class UnknownSession implements Exception {
  /// Creates the exception for [session], in a project whose [known]
  /// sessions are given with the most recently observed one first.
  UnknownSession(this.session, {required Iterable<String> known})
    : known = List.unmodifiable(known);

  /// The identifier that names no known session.
  final String session;

  /// The identifiers of the sessions that are known, the most recently
  /// observed one first.
  final List<String> known;

  /// The most known sessions that [toString] names.
  static const _named = 5;

  /// What is wrong and which sessions there are, in sentences.
  @override
  String toString() {
    final names = known.take(_named).map((name) => '`$name`').join(', ');
    final more = known.length - _named;
    final sessions = switch (known.length) {
      0 => 'No session is known in it.',
      1 => 'The session that is known is $names.',
      _ =>
        'The sessions that are known, the most recently observed one '
            'first, are $names${more > 0 ? ' and $more more' : ''}.',
    };
    return '`--session $session` names no session that is known in this '
        'project. $sessions';
  }
}

/// What one run of the gate gave.
@immutable
final class GateRun {
  /// Creates the record of a run.
  const GateRun({
    required this.outcome,
    required this.timings,
    this.notes = const [],
    this.warnings = const [],
    this.toPerson = const [],
    this.released = false,
    this.reportFailure,
    this.baselineFailure,
    void Function()? recordAnswered,
  }) : _recordAnswered = recordAnswered;

  /// What the gate decided: the result, the message and the path of the
  /// full report.
  final GateOutcome outcome;

  /// How long the parts of the run took.
  final GateTimings timings;

  /// What a person is told of the run besides its result, each a sentence
  /// or two of plain text: where the changed files came from. The full
  /// report closes with them and the timings.
  final List<String> notes;

  /// What the person is warned of, each one line for standard error. A
  /// warning changes no verdict.
  final List<String> warnings;

  /// What the gate tells the person, and not the agent, of the session at
  /// turn end, each a notice of a line or two: what the agent adapter
  /// shows the person beside its answer to the agent. Empty for a run by
  /// hand, and where there is nothing to tell that was not told before.
  /// Where the agent is [released] the first of them says that the gate
  /// still fails.
  final List<String> toPerson;

  /// Whether the agent is released from a gate that still fails: the gate
  /// fails at turn end in the state the agent of the session was last
  /// blocked in, so the agent was told what fails and has changed nothing
  /// since. The agent is then let go and handed nothing more, and the
  /// person is told, in the first of [toPerson]. The [outcome] is the
  /// judgement of this run all the same, and its verdict is that the gate
  /// fails. Never `true` for a run by hand, nor for a gate that passes.
  final bool released;

  /// What to tell the person when the full report could not be written, or
  /// `null` when it was written.
  final String? reportFailure;

  /// What to tell the person when the run could not remove from the
  /// baseline file the entries that no longer match, or `null`: the file
  /// was written, or the run had nothing to remove. Nothing was removed
  /// then, and the result says so.
  final String? baselineFailure;

  final void Function()? _recordAnswered;

  /// Records in the per-session store that the agent of the session was
  /// answered with this run: what was delivered to it, what the person was
  /// told, and the state it was blocked in, or that it was not blocked.
  ///
  /// The turn-end hook calls it once its answer is written, and never
  /// before. An answer that did not get out, because the hook was ended
  /// first, then leaves the store as it was, and the next turn end answers
  /// the same again; a state that was stored first would release an agent
  /// that was never told what fails. It does nothing for a run by hand,
  /// which records nothing.
  void recordAnswered() => _recordAnswered?.call();

  /// This run as the turn-end hook of an agent answers it: with whether
  /// the agent is [released], with [toPerson] as what the person is told,
  /// and with [record] as what [recordAnswered] does.
  GateRun answering({
    required bool released,
    required List<String> toPerson,
    required void Function() record,
  }) => GateRun(
    outcome: outcome,
    timings: timings,
    notes: notes,
    warnings: warnings,
    toPerson: toPerson,
    released: released,
    reportFailure: reportFailure,
    baselineFailure: baselineFailure,
    recordAnswered: record,
  );
}

/// The gate's own timings of one run: what the full report closes with, so
/// that the latency of the gate can be tracked.
@immutable
final class GateTimings {
  /// Creates the timings of a run.
  const GateTimings({
    required this.ownEngine,
    required this.secondEngine,
    required this.merge,
    required this.total,
    this.crossFilePass,
  });

  /// How long assay's own engine took.
  final Duration ownEngine;

  /// How long the cross-file checks took on the whole project, in assay's
  /// own engine after it judged, or `null` where they did not run.
  final Duration? crossFilePass;

  /// How long the second engine took: the standard analysis command, from
  /// the call that starts it to the moment its report is read. The report
  /// is read when assay's own engine lets go of the event loop, so this is
  /// never much less than [ownEngine], however early the command ended.
  final Duration secondEngine;

  /// How long merging and deciding took.
  final Duration merge;

  /// How long the run took as a whole, up to the writing of the full
  /// report. The standard analysis command runs beside assay's engine and
  /// the cross-file checks, so it is about the longer of the two and not
  /// their sum.
  final Duration total;

  /// The timings in one line.
  String get text => [
    "Timings: assay's engine ${_seconds(ownEngine)}",
    switch (crossFilePass) {
      final took? => 'cross-file pass ${_seconds(took)}',
      null => 'cross-file pass not run',
    },
    'standard analysis command ${_seconds(secondEngine)}',
    'merge ${_seconds(merge)}',
    'total ${_seconds(total)}',
  ].join(' * ');

  static String _seconds(Duration time) =>
      '${(time.inMilliseconds / Duration.millisecondsPerSecond).toStringAsFixed(1)} s';
}
