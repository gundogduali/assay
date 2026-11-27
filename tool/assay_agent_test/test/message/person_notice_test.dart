/// What the gate tells the person, and not the agent, at turn end: the
/// text of each notice.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';
import '../support/json_values.dart';

/// The text of [file], a file of the states of the message tests.
String _golden(String file) => File(
  pathIn(Directory.current.path, 'test/goldens/messages/$file'),
).readAsStringSync();

/// The result of a state of the message tests.
GateResult _resultOf(String state) =>
    GateResult.parse(_golden('$state.result.json'));

/// The message composed from [result], in a session in which nothing was
/// delivered yet.
GateMessage _composed(GateResult result) =>
    composeGateMessage(result, .empty).message;

/// The message composed from the result of a state of the message tests.
GateMessage _messageOf(String state) => _composed(_resultOf(state));

/// The result of the state `duplicated_code`, which passes, with [count]
/// advisory violations more of the rule of its first one, in its changed
/// file and each new in the session: a change that writes many numbers
/// without a name.
GateResult _withAdvisory(int count) {
  final result = jsonObject(jsonDecode(_golden('duplicated_code.result.json')));
  final violations = jsonList(result['violations'] ?? const <Object?>[]);
  result['violations'] = [
    ...violations,
    for (var line = 100; line < 100 + count; line++)
      {
        ...jsonObject(violations.first),
        'range': {
          'startLine': line,
          'startColumn': 15,
          'endLine': line,
          'endColumn': 17,
        },
        'fingerprint': line.toRadixString(16).padLeft(64, '0'),
      },
  ];
  return GateResult.of(result);
}

const _reportPath = '.dart_tool/assay/reports/gate-changed.txt';

void main() {
  group('the notice of a gate that could not run', () {
    test('says so in its first line with the reason, then that the change '
        'of the turn was not judged, then what the person can do', () {
      final notice = couldNotRunNotice(
        'The standard analysis command gave no report (exit code 64: No '
        'pubspec.).',
        next: 'run `assay gate --scope changed` in the project.',
      );

      expect(
        notice,
        'assay gate: COULD NOT RUN - The standard analysis command gave no '
        'report (exit code 64: No pubspec.).\n'
        'The change of this turn was not judged.\n'
        'Next: run `assay gate --scope changed` in the project.',
      );
    });

    test('has no line on what to do where nothing is known to do', () {
      expect(
        couldNotRunNotice('Something failed.'),
        'assay gate: COULD NOT RUN - Something failed.\n'
        'The change of this turn was not judged.',
      );
    });

    test('holds the reason in one line, whatever the reason holds', () {
      final notice = couldNotRunNotice(
        'Bad state: no element\r\n#0  first (dart:core)\n\n  #1  main\t(a)',
      );

      expect(
        notice.split('\n').first,
        'assay gate: COULD NOT RUN - Bad state: no element #0 first '
        '(dart:core) #1 main (a)',
      );
      expect(notice.split('\n'), hasLength(2));
    });

    test('shows a character of the reason that a terminal would act on, '
        'such as one of the name of a file', () {
      expect(
        couldNotRunNotice('lib/a\x1B[2J.dart cannot be read.'),
        startsWith(
          r'assay gate: COULD NOT RUN - lib/a\x1B[2J.dart cannot be read.',
        ),
      );
    });

    test('is never longer than its budget, which is far below the 10,000 '
        'characters an agent may cut a message for the person at: a reason '
        'that is longer is cut, and says so', () {
      final notice = couldNotRunNotice(
        List.filled(4000, 'word').join(' '),
        next: 'run it by hand.',
      );

      expect(personNoticeBudget, lessThan(2000));
      expect(notice.length, lessThanOrEqualTo(personNoticeBudget));
      expect(notice.split('\n'), hasLength(3));
      expect(notice.split('\n').first, endsWith(' ...'));
      expect(notice, endsWith('\nNext: run it by hand.'));
    });
  });

  group('the notice of a session that was not observed from its start', () {
    final at = DateTime.utc(2026, 11, 22, 9, 5, 7);
    SessionObservation seenBy(SessionObserver? hook) =>
        SessionObservation(firstObserved: at, firstObservedBy: hook);

    test('says when the session was first seen and by which hook, that '
        'commits made earlier in the session were not judged, and how to '
        'avoid it', () {
      expect(
        firstSeenLateNotice(seenBy(SessionObserver.turnEnd)),
        'assay gate: this session was first seen at 2026-11-22 09:05:07 '
        'UTC, by the turn-end hook, so commits made earlier in this '
        'session were not judged.\n'
        'To avoid this, enable the agent plugin and install assay before a '
        'session starts, and do not remove `.dart_tool/assay_agent` during '
        'a session; a hook at session start that failed says why in '
        '`.dart_tool/assay_agent/hooks.log`.',
      );
      expect(
        firstSeenLateNotice(seenBy(SessionObserver.afterEdit)),
        startsWith(
          'assay gate: this session was first seen at 2026-11-22 09:05:07 '
          'UTC, by the hook after an edit, so commits made earlier in this '
          'session were not judged.\n'
          'To avoid this, enable the agent plugin and install assay before '
          'a session starts, ',
        ),
      );
    });

    test('says, where the hook after an edit failed in the session before '
        'it was first seen, how often, and where the log says why', () {
      expect(
        firstSeenLateNotice(
          seenBy(SessionObserver.turnEnd),
          afterEditFailures: 2,
        ),
        'assay gate: this session was first seen at 2026-11-22 09:05:07 '
        'UTC, by the turn-end hook, so commits made earlier in this '
        'session were not judged.\n'
        'Before that, the hook after an edit failed 2 times in this '
        'session; `.dart_tool/assay_agent/hooks.log` says why.\n'
        'To avoid this, enable the agent plugin and install assay before a '
        'session starts, and do not remove `.dart_tool/assay_agent` during '
        'a session; a hook at session start that failed says why in '
        '`.dart_tool/assay_agent/hooks.log`.',
      );
      expect(
        firstSeenLateNotice(
          seenBy(SessionObserver.afterEdit),
          afterEditFailures: 1,
        ).split('\n')[1],
        'Before that, the hook after an edit failed 1 time in this '
        'session; `.dart_tool/assay_agent/hooks.log` says why.',
      );
    });

    test('tells a user of the agent plugin nothing to wire, as the plugin '
        'wires its hooks itself', () {
      for (final hook in [...SessionObserver.values, null]) {
        expect(
          firstSeenLateNotice(seenBy(hook)),
          isNot(contains('wire')),
          reason: '$hook',
        );
      }
    });

    test('says only to keep the state where the session-start hook saw the '
        'session first, as one that was continued', () {
      expect(
        firstSeenLateNotice(seenBy(SessionObserver.sessionContinued)),
        'assay gate: this session was first seen at 2026-11-22 09:05:07 '
        'UTC, by the session-start hook when the session was continued, so '
        'commits made earlier in this session were not judged.\n'
        'To avoid this, do not remove `.dart_tool/assay_agent` during a '
        'session.',
      );
    });

    test('names no hook where the per-session store does not say which '
        'one it was', () {
      expect(
        firstSeenLateNotice(seenBy(null)),
        startsWith(
          'assay gate: this session was first seen at 2026-11-22 09:05:07 '
          'UTC, so commits made earlier ',
        ),
      );
    });

    test('is within the budget of a notice', () {
      for (final hook in [...SessionObserver.values, null]) {
        expect(
          firstSeenLateNotice(seenBy(hook), afterEditFailures: 123456).length,
          lessThan(personNoticeBudget),
        );
      }
    });
  });

  group('the notice of a gate that still fails in the state the agent was '
      'last blocked in', () {
    final message = _messageOf('compile_errors_first');

    test('says so in its first line with the counts of the first line of '
        'the message of the gate, then that the agent stopped without '
        'changing anything since it was last told, then where the full '
        'report is', () {
      final notice = stillFailingNotice(message, _reportPath);

      expect(
        notice,
        'assay gate: STILL FAILING - 1 blocking, 0 advisory, 1 file not '
        'judged, 2 changed files\n'
        'The agent stopped without changing anything since it was last '
        'told what fails, and was not held again.\n'
        'Full report: $_reportPath',
      );
      expect(
        message.text.split('\n').first,
        'assay gate: FAIL - scope: changed files - 1 blocking, 0 advisory, '
        '1 file not judged, 2 changed files',
      );
    });

    test('counts the configuration errors where the gate fails on '
        'those', () {
      final notice = stillFailingNotice(
        _messageOf('packages_not_fetched'),
        _reportPath,
      );

      expect(
        notice.split('\n').first,
        'assay gate: STILL FAILING - 1 configuration error, nothing is '
        'judged reliably',
      );
    });

    test('is three lines, far below the budget of a notice, and holds '
        'nothing of the message the agent was given', () {
      final notice = stillFailingNotice(message, _reportPath);

      expect(notice.split('\n'), hasLength(3));
      expect(notice.length, lessThan(personNoticeBudget ~/ 3));
      expect(notice, isNot(contains('avoid_non_null_assertion')));
      expect(notice, isNot(contains('Next:')));
    });
  });

  group('the notice of a gate that still fails where the agent was held at '
      'as many turn ends in a row as its agent allows, with no state of the '
      'change to compare', () {
    test('says so in its first line with the counts of the first line of '
        'the message of the gate, then how often the agent was held and why '
        'it was let go, then where the full report is', () {
      final notice = stillFailingUncomparedNotice(
        _messageOf('compile_errors_first'),
        _reportPath,
        heldInARow: 8,
      );

      expect(
        notice,
        'assay gate: STILL FAILING - 1 blocking, 0 advisory, 1 file not '
        'judged, 2 changed files\n'
        'The agent was held at 8 turn ends in a row whose change could not '
        'be compared with the last one, as the gate did not say what the '
        'change holds, and was not held again.\n'
        'Full report: $_reportPath',
      );
    });
  });

  group('the notice of a gate that passes with something new, for an agent '
      'that is not handed it', () {
    test('is the message of the gate where it is within the budget of a '
        'notice, which ends with the line that names the full report', () {
      final result = _resultOf('duplicated_code');

      expect(
        newsNotice(_composed(result), result.reportPath),
        _golden('duplicated_code.message.txt'),
      );
    });

    test('is cut at the end of a line where the message is longer than the '
        'budget of a notice, says where it was cut, and ends with the line '
        'that names the full report', () {
      final message = _composed(_withAdvisory(120));
      const end = ' ...\n\nFull report: $_reportPath';

      final notice = newsNotice(message, _reportPath);

      final kept = notice.substring(0, notice.length - end.length);
      final next = message.text.substring(kept.length + 1).split('\n').first;
      expect(message.text.length, greaterThan(personNoticeBudget));
      expect(notice.length, lessThanOrEqualTo(personNoticeBudget));
      expect(notice, endsWith(end));
      expect(message.text, startsWith('$kept\n'));
      expect(
        kept,
        startsWith(
          'assay gate: PASS - scope: changed files - 0 blocking, 123 '
          'advisory, 1 whole-project result, 1 changed file\n'
          'Next: nothing is required.',
        ),
      );
      expect(
        kept.length + 1 + next.length + end.length,
        greaterThan(personNoticeBudget),
        reason: 'the next line of the message would have fit',
      );
    });
  });

  group('the notice of failures of the hook after an edit', () {
    test('is one line that says how often it failed since the session was '
        'first seen, and where the log is', () {
      expect(
        afterEditFailuresNotice(3),
        'assay gate: the hook after an edit failed 3 times since this '
        'session was first seen; see `.dart_tool/assay_agent/hooks.log`.',
      );
      expect(
        afterEditFailuresNotice(1),
        'assay gate: the hook after an edit failed 1 time since this '
        'session was first seen; see `.dart_tool/assay_agent/hooks.log`.',
      );
    });
  });

  group('the notices that assay cannot be started or used', () {
    test("say for Claude Code to set the command in the plugin's "
        'settings', () {
      final claudeCode = const ClaudeCodeAdapter().assaySetting;

      expect(
        assayMissingNotice('assay is nowhere.', setting: claudeCode),
        'assay gate: COULD NOT RUN - assay is nowhere.\n'
        'The change of this turn was not judged.\n'
        'Next: install assay, or set the command that runs it in the '
        'settings of the agent plugin. This is said once in a session; the '
        'agent is not held while assay is missing.',
      );
      expect(
        assayUnusableNotice(
          'assay writes another schema.',
          setting: claudeCode,
        ),
        'assay gate: COULD NOT RUN - assay writes another schema.\n'
        'The change of this turn was not judged.\n'
        'Next: install a version of assay that writes it, or set the command '
        'that runs one in the settings of the agent plugin. This is said '
        'once in a session; the agent is not held while assay cannot be '
        'used.',
      );
    });

    test('say for another agent where its setting is set', () {
      const other = AssaySetting(
        variable: 'OTHER_AGENT_ASSAY_COMMAND',
        named: 'the variable `OTHER_AGENT_ASSAY_COMMAND`',
        place: 'the variable `OTHER_AGENT_ASSAY_COMMAND`',
      );

      for (final notice in [
        assayMissingNotice('assay is nowhere.', setting: other),
        assayUnusableNotice('assay writes another schema.', setting: other),
      ]) {
        expect(
          notice,
          allOf(
            contains(
              ' in the variable `OTHER_AGENT_ASSAY_COMMAND`. This is said '
              'once in a session;',
            ),
            isNot(contains('settings')),
          ),
        );
      }
    });
  });
}
