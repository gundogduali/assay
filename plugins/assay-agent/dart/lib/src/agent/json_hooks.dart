import 'dart:convert';

import 'package:assay_agent/src/agent/agent_adapter.dart';
import 'package:assay_agent/src/turn_end/turn_end_answer.dart';

/// What every hook input holds, for an agent that hands its hooks one JSON
/// object on standard input which names the event in `hook_event_name` and
/// the session in `session_id`, as Claude Code and Codex do: read from
/// [input], the input of a hook of [event], the identifier of the session,
/// and the JSON object the input is.
///
/// The input is read after one byte order mark that it begins with:
/// Windows PowerShell writes one before what it hands a program on
/// standard input where the code page of the console is UTF-8, and where
/// the input passed through it twice, as through the launcher on Windows
/// after PowerShell wrote it, decoding UTF-8 drops only the first.
///
/// Throws a [FormatException] when [input] is no JSON object, is the input
/// of another event, or names no session.
({String session, Map<String, Object?> content}) readHookInput(
  String input, {
  required String event,
}) {
  final Object? content;
  try {
    content = jsonDecode(
      input.startsWith(_byteOrderMark) ? input.substring(1) : input,
    );
  } on FormatException catch (exception) {
    throw FormatException('The hook input is not JSON (${exception.message})');
  }
  if (content is! Map<String, Object?>) {
    throw const FormatException('The hook input is not a JSON object');
  }
  final named = content['hook_event_name'];
  if (named != event) {
    throw FormatException(
      'The hook input is the one of the event `$named`, and not of `$event`',
    );
  }
  final session = hookInputText(content, 'session_id', hookInputPlace);
  if (session.isEmpty) {
    throw const FormatException('The hook input names an empty `session_id`');
  }
  return (session: session, content: content);
}

/// The byte order mark, U+FEFF, as a character of the decoded input.
const _byteOrderMark = '\uFEFF';

/// How the reasons of [hookInputText] name the hook input itself.
const hookInputPlace = 'The hook input';

/// The text that [object], a JSON object of a hook input which [place]
/// names, holds under [name].
///
/// Throws a [FormatException] when it holds none, or no text.
String hookInputText(Map<String, Object?> object, String name, String place) =>
    switch (object[name]) {
      final String text => text,
      null => throw FormatException('$place has no `$name`'),
      _ => throw FormatException('$place has a `$name` that is not a text'),
    };

/// The answer to [answer], the answer of the turn end, for an agent that
/// reads the answer of its hook at turn end as Claude Code and Codex do:
/// one JSON object on one line of standard output, after the exit code 0.
///
/// The exit code is 0 in every case but a run that was ended: only with 0
/// does the agent read what the hook printed as its decision, and 2 would
/// block the agent with standard error as the reason. A run that was ended
/// answers nothing, and ends with the exit code of a program that its
/// signal ended, which is never 2.
///
/// To a gate that fails the object blocks the stop, with the message as
/// its `reason`. To a gate that passes with something new it is what
/// [newsToAgent] makes of the message, for an agent that is handed news
/// without being held; for one that is handed none, [newsToAgent] is not
/// given, and the news is the first of what the person is told. To every
/// other answer it holds what the person is told and nothing else, and
/// where there is nothing to tell there is no output: the agent stops,
/// and nothing reaches it.
///
/// What the person is told is the object's field `systemMessage`, beside
/// whatever else it decides, which the agent shows the person as a
/// warning. Where the gate could not run it is on standard error as well,
/// before whoever starts the hook by hand. The warnings of the run are on
/// standard error, one to a line, before it.
HookAnswer jsonTurnEndAnswer(
  TurnEndAnswer answer, {
  Map<String, Object?> Function(String message)? newsToAgent,
}) {
  final toPerson = answer.toPerson.join('\n');
  final decision = _decisionOf(answer, {
    if (toPerson.isNotEmpty) _forPerson: toPerson,
  }, newsToAgent: newsToAgent);
  final couldNotRun = answer.kind == TurnEndKind.couldNotRun;
  return HookAnswer(
    exitCode: switch (answer) {
      TurnEndAnswer(kind: TurnEndKind.ended, endedBy: final signal?) =>
        _endedBy + signal.signalNumber,
      _ => 0,
    },
    out: decision.isEmpty ? '' : '${jsonEncode(decision)}\n',
    err: [
      for (final warning in answer.warnings) '$warning\n',
      if (couldNotRun && toPerson.isNotEmpty) '$toPerson\n',
    ].join(),
  );
}

/// The JSON object that the hook prints for [answer], with [shown] as what
/// the person is shown and [newsToAgent] as what hands the agent news where
/// it is given; empty where it prints nothing.
Map<String, Object?> _decisionOf(
  TurnEndAnswer answer,
  Map<String, Object?> shown, {
  required Map<String, Object?> Function(String message)? newsToAgent,
}) {
  final toAgent = answer.toAgent ?? '';
  return switch (answer.kind) {
    TurnEndKind.block => {'decision': 'block', 'reason': toAgent, ...shown},
    TurnEndKind.passWithNews when newsToAgent != null => {
      ...newsToAgent(toAgent),
      ...shown,
    },
    TurnEndKind.passWithNews ||
    TurnEndKind.silentPass ||
    TurnEndKind.stillFailing ||
    TurnEndKind.couldNotRun => shown,
    TurnEndKind.ended => const {},
  };
}

/// What the exit code of a program that a signal ended is, before the
/// number of the signal is added, as a POSIX shell gives it.
const _endedBy = 128;

/// The field of the JSON object a hook prints whose text the agent shows
/// to the person as a warning.
const _forPerson = 'systemMessage';
