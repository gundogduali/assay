/// The agent adapter of Codex at session start, in memory: what it reads
/// from the hook input, faked from Codex's hook schemas at the tag the
/// fakes follow.
library;

import 'dart:convert';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/codex_protocol.dart';

const _adapter = CodexAdapter();

/// Matches the [FormatException] of an input that is not a session-start
/// input, whose message [message] matches.
Matcher _malformed(Object message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', message),
);

void main() {
  group("what Codex's hook input at session start says, as of "
      '$codexTag', () {
    test('the session that starts', () {
      expect(
        _adapter.readSessionStart(codexSessionStartInput('startup')).session,
        codexSession,
      );
    });

    test('that the session opens when it is new, comes after the '
        'conversation was cleared, or is forked from another: nothing was '
        'done in it before', () {
      for (final source in ['startup', 'clear', 'fork']) {
        expect(
          _adapter.readSessionStart(codexSessionStartInput(source)).opens,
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
          _adapter.readSessionStart(codexSessionStartInput(source)).opens,
          isFalse,
          reason: source,
        );
      }
    });

    test('is read without the fields it does not need, with no transcript, '
        'and with a field it does not know', () {
      final least = jsonEncode({
        'session_id': codexSession,
        'hook_event_name': 'SessionStart',
        'source': 'startup',
      });
      final more = codexSessionStartInput('startup', {
        'transcript_path': null,
        'a_field_of_a_later_version': {'any': 1},
      });

      expect(_adapter.readSessionStart(least).opens, isTrue);
      expect(_adapter.readSessionStart(more).session, codexSession);
    });

    test('is malformed without a session identifier, and when it does not '
        'say how the session started', () {
      expect(
        () => _adapter.readSessionStart(
          codexSessionStartInput('startup', {'session_id': null}),
        ),
        _malformed('The hook input has no `session_id`'),
      );
      expect(
        () => _adapter.readSessionStart(
          codexSessionStartInput('startup', {'session_id': ''}),
        ),
        _malformed('The hook input names an empty `session_id`'),
      );
      expect(
        () => _adapter.readSessionStart(
          codexSessionStartInput('startup', {'source': null}),
        ),
        _malformed('The hook input has no `source`'),
      );
      expect(
        () => _adapter.readSessionStart(
          codexSessionStartInput('startup', {'source': 7}),
        ),
        _malformed('The hook input has a `source` that is not a text'),
      );
    });

    test('is malformed when it is the input of another event, or no JSON '
        'object', () {
      expect(
        () => _adapter.readSessionStart(
          codexSessionStartInput('startup', {'hook_event_name': 'Stop'}),
        ),
        _malformed(
          'The hook input is the one of the event `Stop`, and not of '
          '`SessionStart`',
        ),
      );
      expect(
        () => _adapter.readSessionStart('source=startup'),
        _malformed(startsWith('The hook input is not JSON')),
      );
      expect(
        () => _adapter.readSessionStart('["SessionStart"]'),
        _malformed('The hook input is not a JSON object'),
      );
    });
  });
}
