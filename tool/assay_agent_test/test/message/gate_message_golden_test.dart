/// The message the agent plugin composes from the JSON result of the gate
/// is the message the gate of `assay_cli` composed for the same state.
///
/// Each state under `test/goldens/messages/` is three files: the result of
/// `assay gate --scope changed --reporter json:<file>` without the message
/// it carried (`.result.json`), the message that the gate composed in the
/// same run (`.message.txt`), and whether it was to be handed over, with
/// what the session's record of what was delivered held before and after
/// where the state needs one (`.expected.json`). They were written by the
/// gate of `assay_cli` before the message moved into the plugin: the
/// states in a throwaway repository with assay's own engine, and those
/// that need a record of what was delivered or text that no file holds by
/// its decision in process, with its JSON reporter. The last state is one
/// of the project judgement, which the plugin does not hand over but reads
/// alike.
///
/// The messages of the four states whose change holds a new suppression,
/// `pass_with_news`, `cut_by_the_budget`, `new_suppressions` and
/// `pass_after_earlier_deliveries`, differ from those of the gate of
/// `assay_cli` by intent: in the plugin a new suppression blocks the turn
/// end of an agent session, justified or not, and the message says so.
/// Their texts were written by the plugin from the same results.
///
/// The two states whose change holds a new coverage-ignore comment came
/// after the message moved into the plugin: `new_coverage_ignores`, where
/// the gate passes, and `suppressions_and_coverage_ignores`, where it fails
/// and the change holds a new suppression too. Their results were written
/// by the gate of `assay_cli` in a throwaway repository, with assay's own
/// engine, and their messages by the plugin: a new coverage-ignore comment
/// blocks the turn end as a new suppression does.
///
/// The state `duplicated_code` came after them too: its result was written
/// by the gate of `assay_cli` in a throwaway repository, with assay's own
/// engine, on a change that copies the middle of a function copied in two
/// screens since a mark that holds the regions of the two copies, and its
/// message by the plugin. Only the region of the new copy is handed over,
/// with the places of the two copies it repeats.
///
/// The state `project_file` came after it: its result was written by the
/// gate of `assay_cli` in a throwaway repository, with assay's own engine,
/// on a change that lets the app send requests over plain HTTP in its
/// Android manifest since a mark that holds the result of the manifest
/// that stood, which lets the release build be debugged, and its message
/// by the plugin. Only the result the change made is handed over, under
/// "Whole project", and the turn end is not blocked.
///
/// The state `advisory_violations_fail` came after it: its result was
/// written by the decision of the gate of `assay_cli` in process, with its
/// JSON reporter, on a change of two files of a project that sets
/// `assay.gate.fail_on_advisory: true`, each with an advisory violation,
/// one of which the baseline holds; and its message by the plugin. The
/// advisory violations fail the gate, so the message lists them as what to
/// fix, the one in the baseline too, as its file was changed.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';
import '../support/json_values.dart';

/// The states, each by the name of its files.
const _states = [
  'blocking_violations',
  'compile_errors_first',
  'packages_not_fetched',
  'baseline_growth',
  'pass_with_news',
  'cut_by_the_budget',
  'cross_file_part',
  'new_suppressions',
  'control_characters',
  'pass_after_earlier_deliveries',
  'pass_with_nothing_new',
  'project_judgement',
  'new_coverage_ignores',
  'suppressions_and_coverage_ignores',
  'duplicated_code',
  'project_file',
  'advisory_violations_fail',
];

String _golden(String name) => File(
  pathIn(Directory.current.path, 'test/goldens/messages/$name'),
).readAsStringSync();

List<String>? _keys(Object? value) =>
    value == null ? null : [for (final key in jsonList(value)) jsonText(key)];

void main() {
  group('the message composed from the JSON result of the gate', () {
    for (final state in _states) {
      test('is the message of the gate for the state $state', () {
        final result = GateResult.parse(_golden('$state.result.json'));
        final expected = jsonObject(
          jsonDecode(_golden('$state.expected.json')),
        );
        final before = _keys(expected['deliveredBefore']) ?? const [];

        final (:message, :delivered) = composeGateMessage(
          result,
          DeliveredRecord(before),
        );

        expect(message.text, _golden('$state.message.txt'));
        expect(message.deliver, expected['deliver']);
        expect(message.text.length, lessThanOrEqualTo(GateMessage.budget));
        expect(
          message.text.split('\n').first,
          endsWith(' - ${message.counts}'),
        );
        if (_keys(expected['deliveredAfter']) case final after?) {
          expect(delivered.keys.toList()..sort(), after);
        }
      });
    }
  });

  group('the result of a project-file check', () {
    test('is handed over once: the next turn end in the same state hands '
        'nothing over, and neither blocks', () {
      final result = GateResult.parse(_golden('project_file.result.json'));

      final first = composeGateMessage(result, .empty);
      final again = composeGateMessage(result, first.delivered);

      expect(result.violations.map((violation) => violation.source), [
        ViolationSource.projectFile,
        ViolationSource.projectFile,
      ]);
      expect(first.message.deliver, isTrue);
      expect(first.message.text, startsWith('assay gate: PASS '));
      expect(again.message.deliver, isFalse);
      expect(again.delivered.keys, first.delivered.keys);
    });
  });

  group('the message of a state cut by the budget', () {
    test('fills the budget, and keeps the heading of every later part with '
        'a count of what was left out', () {
      final (:message, delivered: _) = composeGateMessage(
        GateResult.parse(_golden('cut_by_the_budget.result.json')),
        .empty,
      );

      expect(message.text.length, greaterThan(GateMessage.budget - 100));
      expect(
        message.text,
        contains(
          'New suppressions (1) - they block the turn end, justified or not. '
          'Fix what each one hides and delete it; do not add suppressions to '
          'pass the gate. If the person asked for a suppression, tell the '
          'person so and leave it\n'
          '  +1 more in the full report',
        ),
      );
      expect(message.text, endsWith('Full report: ${_reportPath()}'));
    });
  });

  group('a message composed again with the record it gave', () {
    test('hands nothing over when the gate passes and nothing is new', () {
      final result = GateResult.parse(_golden('cross_file_part.result.json'));

      final first = composeGateMessage(result, .empty);
      final again = composeGateMessage(result, first.delivered);

      expect(first.message.deliver, isTrue);
      expect(again.message.deliver, isFalse);
      expect(again.message.text.split('\n')[1], 'Nothing new to hand over.');
    });

    test('says only what was not delivered before when the gate passes', () {
      final result = GateResult.parse(_golden('cross_file_part.result.json'));
      final [delivered, _] = [
        for (final violation in result.violations)
          if (!(violation.inMark ?? false)) violation,
      ];

      final (:message, delivered: _) = composeGateMessage(
        result,
        DeliveredRecord([delivered.fingerprint]),
      );

      expect(message.deliver, isTrue);
      expect(message.text, contains('Whole project (1 new)'));
      expect(message.text, isNot(contains('${delivered.file}\n')));
    });

    test('says everything again when the gate fails', () {
      final result = GateResult.parse(_golden('new_suppressions.result.json'));

      final first = composeGateMessage(result, .empty);
      final again = composeGateMessage(result, first.delivered);

      expect(again.message.text, first.message.text);
      expect(again.message.deliver, isTrue);
    });
  });
}

String _reportPath() => '.dart_tool/assay/reports/gate-changed.txt';
