/// The agent adapter of Claude Code at session start, in memory: what it
/// reads from the hook input.
library;

import 'dart:convert';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

const _adapter = ClaudeCodeAdapter();

/// The input Claude Code gives a hook of its event `SessionStart`, for a
/// session that started as [source] says, with [more] added or in place of
/// its fields. The fields are the ones its hook documentation names.
String _hookInput(String source, [Map<String, Object?> more = const {}]) =>
    jsonEncode({
      'session_id': 'abc123',
      'transcript_path': '/Users/someone/.claude/projects/p/abc123.jsonl',
      'cwd': '/work/project',
      'permission_mode': 'default',
      'hook_event_name': 'SessionStart',
      'source': source,
      'model': 'a-model',
      ...more,
    });

/// Matches the [FormatException] of an input that is not a session-start
/// input, whose message [message] matches.
Matcher _malformed(Object message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', message),
);

void main() {
  group("what Claude Code's hook input at session start says", () {
    test('the session that starts', () {
      expect(
        _adapter.readSessionStart(_hookInput('startup')).session,
        'abc123',
      );
    });

    test('that the session opens when it is new, comes after the '
        'conversation was cleared, or is forked from another: nothing was '
        'done in it before', () {
      for (final source in ['startup', 'clear', 'fork']) {
        expect(
          _adapter.readSessionStart(_hookInput(source)).opens,
          isTrue,
          reason: source,
        );
      }
    });

    test('that the session goes on from earlier work when it is resumed or '
        'its conversation was compacted, and for a way of starting the '
        'adapter does not know: none of them is taken for the start of the '
        "session's work", () {
      for (final source in ['resume', 'compact', 'something-new']) {
        expect(
          _adapter.readSessionStart(_hookInput(source)).opens,
          isFalse,
          reason: source,
        );
      }
    });

    test('is read without the fields it does not need, and with the ones '
        'a resumed session adds', () {
      final least = jsonEncode({
        'session_id': 'abc123',
        'hook_event_name': 'SessionStart',
        'source': 'startup',
      });
      final resumed = _hookInput('resume', {
        'seconds_since_last_response': 5400,
        'context_tokens': 182340,
        'prompt_cache_likely_expired': true,
        'estimated_cache_write_usd': 1.1396,
        'session_title': 'A title',
      });

      expect(_adapter.readSessionStart(least).opens, isTrue);
      expect(_adapter.readSessionStart(resumed).session, 'abc123');
    });

    test('is malformed without a session identifier, and when it does not '
        'say how the session started', () {
      expect(
        () => _adapter.readSessionStart(
          _hookInput('startup', {'session_id': null}),
        ),
        _malformed('The hook input has no `session_id`'),
      );
      expect(
        () =>
            _adapter.readSessionStart(_hookInput('startup', {'source': null})),
        _malformed('The hook input has no `source`'),
      );
      expect(
        () => _adapter.readSessionStart(_hookInput('startup', {'source': 7})),
        _malformed('The hook input has a `source` that is not a text'),
      );
    });

    test('is malformed when it is the input of another event', () {
      expect(
        () => _adapter.readSessionStart(
          _hookInput('startup', {'hook_event_name': 'Stop'}),
        ),
        _malformed(
          'The hook input is the one of the event `Stop`, and not of '
          '`SessionStart`',
        ),
      );
    });
  });
}
