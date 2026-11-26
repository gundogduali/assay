/// The hook protocol of Codex, as the tests fake it: the inputs Codex gives
/// the hooks of the three events the plugin wires, and the answer of the
/// hook at turn end read as strictly as Codex reads it.
///
/// The inputs and the answer follow the schemas of Codex's hook inputs and
/// outputs and its hook documentation at the tag [codexTag] of the
/// openai/codex repository. The schemas are not copied here: the inputs
/// hold every field they require, with values of the forms they give.
library;

import 'dart:convert';

import 'package:test/test.dart';

/// The tag of the openai/codex repository whose hook schemas and hook
/// documentation the inputs and the reading of the answer follow.
const codexTag = 'rust-v0.172.0';

/// The identifier Codex gives a session, a UUID, as the inputs name it.
const codexSession = '019ac3f2-7d41-7c80-9e15-2b6f0d8a4c11';

/// The fields every hook input of Codex holds, for a hook of [event].
Map<String, Object?> _common(String event) => {
  'session_id': codexSession,
  'transcript_path':
      '/Users/someone/.codex/sessions/2026/11/27/'
      'rollout-2026-11-27T09-00-00-$codexSession.jsonl',
  'cwd': '/work/project',
  'hook_event_name': event,
  'model': 'a-model',
  'permission_mode': 'default',
};

/// The input Codex gives a hook of its event `SessionStart`, for a session
/// that started as [source] says, with [more] added or in place of its
/// fields.
String codexSessionStartInput(
  String source, [
  Map<String, Object?> more = const {},
]) => jsonEncode({..._common('SessionStart'), 'source': source, ...more});

/// The input Codex gives a hook of its event `PostToolUse` after the tool
/// [tool] ran with [toolInput] and answered [toolResponse], with [more]
/// added or in place of its fields.
String codexAfterToolInput(
  String tool,
  Object? toolInput, {
  Object toolResponse = 'Done.',
  Map<String, Object?> more = const {},
}) => jsonEncode({
  ..._common('PostToolUse'),
  'turn_id': 'turn-1',
  'tool_name': tool,
  'tool_use_id': 'call_01ABC123',
  'tool_input': toolInput,
  'tool_response': toolResponse,
  ...more,
});

/// The input Codex gives a hook of its event `PostToolUse` after its edit
/// tool `apply_patch` applied [patch], with [more] added or in place of its
/// fields. Codex hands the hook the patch text as the tool's `command`,
/// and the tool's answer as text.
String codexPatchInput(String patch, {Map<String, Object?> more = const {}}) =>
    codexAfterToolInput(
      'apply_patch',
      {'command': patch},
      toolResponse: 'Success. Updated the following files:\nM lib/a.dart\n',
      more: more,
    );

/// The input Codex gives a hook of its event `Stop`, which runs when the
/// agent has finished responding, with [more] added or in place of its
/// fields.
String codexStopInput([Map<String, Object?> more = const {}]) => jsonEncode({
  ..._common('Stop'),
  'turn_id': 'turn-1',
  'stop_hook_active': false,
  'last_assistant_message': 'I have completed the refactoring.',
  ...more,
});

/// What Codex makes of the answer of a hook at turn end that ended with 0.
final class CodexStopOutput {
  const CodexStopOutput._({required this.reason, required this.shown});

  /// The prompt with which Codex continues the turn, the reason of a
  /// block; `null` where the agent stops.
  final String? reason;

  /// What Codex shows the person as a warning, or `null`.
  final String? shown;

  /// Whether Codex continues the turn: the hook blocked the stop.
  bool get blocks => reason != null;
}

/// Reads [out], what a hook at turn end that ended with 0 printed on
/// standard output, as strictly as Codex reads it, and fails the test where
/// Codex would take it for a hook that failed.
///
/// Nothing at all lets the agent stop. Anything else is one JSON object on
/// one line, of the fields Codex takes for the event and nothing else,
/// each of its type: a `hookSpecificOutput` above all is refused. A
/// `decision` is `"block"`, and then the `reason` is a text that is not
/// empty. The plugin never asks Codex to stop the session, and so never
/// sets `continue`; nor does it give a reason without a block.
CodexStopOutput readCodexStopOutput(String out) {
  if (out.isEmpty) return const CodexStopOutput._(reason: null, shown: null);
  final answer = _objectIn(out);
  final shown = switch (answer) {
    {'systemMessage': final String shown} => shown,
    _ => null,
  };
  return switch (answer) {
    {'decision': 'block', 'reason': final String reason}
        when reason.trim().isNotEmpty =>
      CodexStopOutput._(reason: reason, shown: shown),
    _ when !answer.containsKey('decision') && !answer.containsKey('reason') =>
      CodexStopOutput._(reason: null, shown: shown),
    _ => fail('A block with no reason, or a reason with no block: $out'),
  };
}

/// The one JSON object that [out] holds on one line, which has no field
/// Codex does not take at turn end, none of another type, and none that
/// stops the session.
Map<String, Object?> _objectIn(String out) {
  if (!out.endsWith('}\n') || out.trim().contains('\n')) {
    fail('The answer is not one JSON object on one line:\n$out');
  }
  final answer = jsonDecode(out);
  if (answer is! Map<String, Object?> || answer.isEmpty) {
    fail('The answer is no object with a field: $out');
  }
  for (final MapEntry(key: field, :value) in answer.entries) {
    switch (_ofItsType(field, value)) {
      case null:
        fail('Codex takes no field `$field` at turn end: $out');
      case false:
        fail('The field `$field` is not of the type Codex takes: $out');
      case true:
    }
  }
  if (answer.containsKey('continue')) fail('The answer stops Codex: $out');
  return answer;
}

/// Whether [value] is of the type Codex takes for [field], one of the
/// fields of the JSON object a hook at turn end prints; `null` where Codex
/// takes no such field, and the whole object is then invalid.
bool? _ofItsType(String field, Object? value) => switch (field) {
  'continue' || 'suppressOutput' => value is bool,
  'stopReason' || 'systemMessage' || 'decision' || 'reason' => value is String,
  _ => null,
};
