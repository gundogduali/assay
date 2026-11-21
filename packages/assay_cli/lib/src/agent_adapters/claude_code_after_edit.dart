import 'dart:convert';

import 'package:assay_cli/src/ledger/file_touch.dart';

/// The touch of a file that [input] tells of: the input Claude Code gives,
/// on standard input, to a hook of its event `PostToolUse`, which runs after
/// a tool ran. `null` for a tool that is not known to write a file: there
/// is nothing to record then.
///
/// It reads the fields that agent's hook documentation names: `session_id`,
/// `hook_event_name`, `tool_name` and `tool_input`; of the tool `Edit` its
/// `file_path`, `old_string`, `new_string` and `replace_all`; of the tool
/// `Write` its `file_path` and `content`, and from `tool_response` the
/// `type`, which is `create` for a file that did not exist before.
///
/// Throws a [FormatException] when [input] is not such an input. The input
/// of another event is none: before a tool ran, the file does not hold the
/// edit yet.
FileTouch? claudeCodeFileTouch(String input) {
  final Object? content;
  try {
    content = jsonDecode(input);
  } on FormatException catch (exception) {
    throw FormatException('The hook input is not JSON (${exception.message})');
  }
  if (content is! Map<String, Object?>) {
    throw const FormatException('The hook input is not a JSON object');
  }
  final event = content['hook_event_name'];
  if (event != _afterTool) {
    throw FormatException(
      'The hook input is the one of the event `$event`, and not of '
      '`$_afterTool`',
    );
  }
  final session = _textOf(content, 'session_id', 'The hook input');
  if (session.isEmpty) {
    throw const FormatException('The hook input names an empty `session_id`');
  }
  final tool = _textOf(content, 'tool_name', 'The hook input');
  final toolInput = content['tool_input'];
  if (toolInput is! Map<String, Object?>) {
    throw const FormatException(
      'The hook input has no `tool_input` that is a JSON object',
    );
  }
  final place = 'The `tool_input` of `$tool`';
  final FileChange change;
  switch (tool) {
    case 'Edit':
      change = TextReplaced(
        before: _textOf(toolInput, 'old_string', place),
        after: _textOf(toolInput, 'new_string', place),
        everywhere: toolInput['replace_all'] == true,
      );
    case 'Write':
      change = FileWritten(
        content: _textOf(toolInput, 'content', place),
        existedBefore: switch (content['tool_response']) {
          {'type': 'create'} => false,
          _ => true,
        },
      );
    default:
      return null;
  }
  return FileTouch(
    session: session,
    file: _textOf(toolInput, 'file_path', place),
    change: change,
  );
}

/// The event whose hooks run after a tool ran.
const _afterTool = 'PostToolUse';

String _textOf(Map<String, Object?> object, String name, String place) =>
    switch (object[name]) {
      final String text => text,
      null => throw FormatException('$place has no `$name`'),
      _ => throw FormatException('$place has a `$name` that is not a text'),
    };
