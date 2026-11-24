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

  group('the message of a state cut by the budget', () {
    test('fills the budget, and keeps the heading of every later part with '
        'a count of what was left out', () {
      final (:message, delivered: _) = composeGateMessage(
        GateResult.parse(_golden('cut_by_the_budget.result.json')),
        DeliveredRecord.empty,
      );

      expect(message.text.length, greaterThan(GateMessage.budget - 100));
      expect(
        message.text,
        contains('New suppressions (1)\n  +1 more in the full report'),
      );
      expect(message.text, endsWith('Full report: ${_reportPath()}'));
    });
  });

  group('a message composed again with the record it gave', () {
    test('hands nothing over when the gate passes and nothing is new', () {
      final result = GateResult.parse(_golden('pass_with_news.result.json'));

      final first = composeGateMessage(result, DeliveredRecord.empty);
      final again = composeGateMessage(result, first.delivered);

      expect(first.message.deliver, isTrue);
      expect(again.message.deliver, isFalse);
      expect(again.message.text.split('\n')[1], 'Nothing new to hand over.');
    });

    test('says everything again when the gate fails', () {
      final result = GateResult.parse(_golden('new_suppressions.result.json'));

      final first = composeGateMessage(result, DeliveredRecord.empty);
      final again = composeGateMessage(result, first.delivered);

      expect(again.message.text, first.message.text);
      expect(again.message.deliver, isTrue);
    });
  });
}

String _reportPath() => '.dart_tool/assay/reports/gate-changed.txt';
