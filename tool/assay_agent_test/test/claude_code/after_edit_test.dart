import 'dart:convert';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

/// The input Claude Code gives a hook after the tool [tool] ran with
/// [toolInput] and answered [toolResponse], with [more] added or in place
/// of its other fields. The fields are the ones its hook documentation
/// names.
String _hookInput(
  String tool,
  Map<String, Object?> toolInput, {
  Object? toolResponse,
  Map<String, Object?> more = const {},
}) => jsonEncode({
  'session_id': 'abc123',
  'transcript_path': '/Users/someone/.claude/projects/p/abc123.jsonl',
  'cwd': '/work/project',
  'permission_mode': 'default',
  'hook_event_name': 'PostToolUse',
  'tool_name': tool,
  'tool_input': toolInput,
  'tool_response': ?toolResponse,
  'tool_use_id': 'toolu_01ABC123',
  'duration_ms': 12,
  ...more,
});

/// What [value], touches of files, a touch or what was done to a file,
/// says, field by field: the plugin's forms compare by identity, the tests
/// by content.
String? _described(Object? value) => switch (value) {
  null => null,
  List<Object?>() => '[${value.map(_described).join(', ')}]',
  FileTouch(:final session, :final file, :final change) =>
    'FileTouch($session, $file, ${_described(change)})',
  TextReplaced(:final before, :final after) =>
    'TextReplaced(${jsonEncode(before)}, ${jsonEncode(after)})',
  FileWritten(:final existedBefore) => 'FileWritten($existedBefore)',
  _ => '$value',
};

void main() {
  group("what Claude Code's hook input after a tool ran says of a touch", () {
    test('for an edit: the session, the file, and the text that was '
        'replaced with the text that replaced it', () {
      final touches = const ClaudeCodeAdapter().readFileTouches(
        _hookInput('Edit', {
          'file_path': '/work/project/lib/a.dart',
          'old_string': 'int a = 1;',
          'new_string': 'int a = 2;',
          'replace_all': false,
        }),
      );

      expect(
        _described(touches),
        _described([
          const FileTouch(
            session: 'abc123',
            file: '/work/project/lib/a.dart',
            change: TextReplaced(before: 'int a = 1;', after: 'int a = 2;'),
          ),
        ]),
      );
    });

    test('for an edit of every place the text stood in: the two texts '
        'alike, since where a text was put is told from the file', () {
      final touches = const ClaudeCodeAdapter().readFileTouches(
        _hookInput('Edit', {
          'file_path': '/work/project/lib/a.dart',
          'old_string': 'a',
          'new_string': 'b',
          'replace_all': true,
        }),
      );

      expect(
        _described(touches.single.change),
        _described(const TextReplaced(before: 'a', after: 'b')),
      );
    });

    test('for an edit that does not say where it replaced: one place', () {
      final touches = const ClaudeCodeAdapter().readFileTouches(
        _hookInput('Edit', {
          'file_path': '/work/project/lib/a.dart',
          'old_string': 'a',
          'new_string': 'b',
        }),
      );

      expect(
        _described(touches.single.change),
        _described(const TextReplaced(before: 'a', after: 'b')),
      );
    });

    test('for a write of a new file: that the file did not exist '
        'before', () {
      final touches = const ClaudeCodeAdapter().readFileTouches(
        _hookInput(
          'Write',
          {'file_path': '/work/project/lib/new.dart', 'content': 'int n = 1;'},
          toolResponse: {
            'filePath': '/work/project/lib/new.dart',
            'type': 'create',
          },
        ),
      );

      expect(
        _described(touches),
        _described([
          const FileTouch(
            session: 'abc123',
            file: '/work/project/lib/new.dart',
            change: FileWritten(existedBefore: false),
          ),
        ]),
      );
    });

    test('for a full overwrite: that the file existed before', () {
      final touches = const ClaudeCodeAdapter().readFileTouches(
        _hookInput(
          'Write',
          {'file_path': '/work/project/lib/a.dart', 'content': 'int a = 3;'},
          toolResponse: {
            'filePath': '/work/project/lib/a.dart',
            'type': 'update',
          },
        ),
      );

      expect(
        _described(touches.single.change),
        _described(const FileWritten(existedBefore: true)),
      );
    });

    test('for a write that does not say whether it created the file: that '
        'the file existed before, which claims nothing of what it held', () {
      for (final toolResponse in [null, 'written', <String, Object?>{}]) {
        final touches = const ClaudeCodeAdapter().readFileTouches(
          _hookInput('Write', {
            'file_path': '/work/project/lib/a.dart',
            'content': 'int a = 3;',
          }, toolResponse: toolResponse),
        );

        expect(
          _described(touches.single.change),
          _described(const FileWritten(existedBefore: true)),
          reason: 'the answer of the tool: $toolResponse',
        );
      }
    });

    test('for a write whose input does not name the content: a touch all '
        'the same, since what was written is read from the file and not '
        'from the input', () {
      final touches = const ClaudeCodeAdapter().readFileTouches(
        _hookInput('Write', {'file_path': '/work/project/lib/a.dart'}),
      );

      expect(
        _described(touches),
        _described([
          const FileTouch(
            session: 'abc123',
            file: '/work/project/lib/a.dart',
            change: FileWritten(existedBefore: true),
          ),
        ]),
      );
    });

    test('nothing for a tool that is not known to write a file', () {
      for (final tool in [
        'Read',
        'Bash',
        'NotebookEdit',
        'mcp__files__write',
      ]) {
        expect(
          const ClaudeCodeAdapter().readFileTouches(
            _hookInput(tool, {'file_path': '/work/project/lib/a.dart'}),
          ),
          isEmpty,
          reason: 'the tool `$tool`',
        );
      }
    });

    test('cannot be read from an input that is not the one of the hook '
        'after a tool ran', () {
      final edit = {
        'file_path': '/work/project/lib/a.dart',
        'old_string': 'a',
        'new_string': 'b',
      };
      final malformed = {
        'no text at all': '',
        'no JSON': 'session_id=abc123',
        'no JSON object': '["Edit"]',
        'no session': _hookInput('Edit', edit, more: {'session_id': null}),
        'an empty session': _hookInput('Edit', edit, more: {'session_id': ''}),
        'no tool': _hookInput('Edit', edit, more: {'tool_name': 7}),
        'no input of the tool': _hookInput(
          'Edit',
          edit,
          more: {'tool_input': 'lib/a.dart'},
        ),
        'an edit with no file': _hookInput(
          'Edit',
          {...edit}..remove('file_path'),
        ),
        'an edit with no old text': _hookInput(
          'Edit',
          {...edit}..remove('old_string'),
        ),
        'an edit with no new text': _hookInput('Edit', {
          ...edit,
          'new_string': 1,
        }),
        'a write with no file': _hookInput('Write', {'content': 'int a = 1;'}),
        // Before the tool ran the file does not hold the edit yet.
        'another event': _hookInput(
          'Edit',
          edit,
          more: {'hook_event_name': 'PreToolUse'},
        ),
      };

      for (final MapEntry(key: what, value: input) in malformed.entries) {
        expect(
          () => const ClaudeCodeAdapter().readFileTouches(input),
          throwsFormatException,
          reason: what,
        );
      }
    });
  });
}
