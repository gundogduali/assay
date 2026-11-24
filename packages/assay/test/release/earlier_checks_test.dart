import 'dart:convert';

import 'package:test/test.dart';

// The release checks are scripts of the workspace and in no package, so
// what they are built of is reached by its path.
import '../../../../tool/release/earlier_checks.dart';

/// A report of the test runner in its JSON form, of one file whose loading
/// is a hidden test, with the tests [tests]: each name with its result,
/// where `skipped` stands for a test that was skipped, which the runner
/// reports as a success.
String _report(String file, Map<String, String> tests) => [
  {
    'type': 'suite',
    'suite': {'id': 0, 'platform': 'vm', 'path': file},
  },
  for (final (index, MapEntry(key: name, value: result)) in {
    'loading $file': 'success',
    ...tests,
  }.entries.indexed) ...[
    {
      'type': 'testStart',
      'test': {'id': index, 'name': name, 'suiteID': 0},
    },
    {
      'type': 'testDone',
      'testID': index,
      'result': result == 'skipped' ? 'success' : result,
      'hidden': index == 0,
      'skipped': result == 'skipped',
    },
  ],
  {'type': 'done', 'success': true},
].map(jsonEncode).join('\n');

const HeldByTests _check = (
  name: 'the check',
  package: 'packages/assay',
  file: 'test/held_test.dart',
  words: 'of the registry',
);

void main() {
  group('the earlier checks a test file holds', () {
    test('pass when every test of the check passed, counting only the '
        'tests whose names hold its words', () {
      final tests = testsOfJsonReport(
        _report('test/held_test.dart', {
          'rules of the registry': 'success',
          'presets of the registry': 'success',
          'something else': 'failure',
        }),
      );

      final outcome = outcomeOfTests(_check, tests, '');

      expect(outcome.ran, 2);
      expect(outcome.failed, isEmpty);
    });

    test('fail on a test of the check that failed, and on a file that '
        'could not be loaded', () {
      final failed = testsOfJsonReport(
        _report('test/held_test.dart', {'rules of the registry': 'failure'}),
      );
      final unloaded = testsOfJsonReport(
        _report(
          'test/held_test.dart',
          {},
        ).replaceFirst('"result":"success"', '"result":"error"'),
      );

      expect(outcomeOfTests(_check, failed, '').failed, [
        'failed: rules of the registry',
      ]);
      expect(outcomeOfTests(_check, unloaded, '').failed, [
        'could not load: loading test/held_test.dart',
      ]);
    });

    test('fail on a test of the check that was skipped, which proves '
        'nothing', () {
      final tests = testsOfJsonReport(
        _report('test/held_test.dart', {
          'rules of the registry': 'success',
          'presets of the registry': 'skipped',
        }),
      );

      expect(outcomeOfTests(_check, tests, '').failed, [
        'skipped: presets of the registry',
      ]);
    });

    test('fail when no test holds the check, as after a test was '
        'renamed', () {
      final tests = testsOfJsonReport(
        _report('test/held_test.dart', {'rules of a list': 'success'}),
      );

      expect(outcomeOfTests(_check, tests, '').failed, [
        'no test of test/held_test.dart holds it',
      ]);
    });
  });
}
