import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/json_values.dart';
import '../support/results.dart';

Map<String, Object?> _decoded(AssayResult result) =>
    jsonDecode(const JsonReporter().report(result)) as Map<String, Object?>;

List<Map<String, Object?>> _violationsOf(Map<String, Object?> written) =>
    jsonObjects(written['violations']);

void main() {
  group('the JSON reporter, for a result of a check against a baseline,', () {
    final written = _decoded(resultAgainstBaseline());

    test('says of each violation whether the baseline holds it', () {
      expect(
        [
          for (final violation in _violationsOf(written))
            (violation['file'], violation['rule'], violation['baseline']),
        ],
        [
          ('lib/new.dart', 'avoid_dynamic', 'new'),
          ('lib/old.dart', 'avoid_dynamic', 'known'),
          ('lib/old.dart', 'max_function_length', 'known'),
        ],
      );
    });

    test('counts the known violations, and counts them in their tier as '
        'well', () {
      expect(written['summary'], {
        'filesJudged': 2,
        'filesNotJudged': 0,
        'blocking': 2,
        'advisory': 1,
        'newSuppressions': 0,
        'newCoverageIgnores': 0,
        'inBaseline': 2,
        'crossFile': 0,
        'projectFile': 0,
      });
    });

    test('gives the file of the baseline, its size, the entries removed in '
        'this run and the growth records', () {
      expect(written['baseline'], {
        'file': 'assay_baseline.json',
        'size': 4,
        'removedNow': 1,
        'growth': [
          {'seq': 1, 'at': '2026-11-20T12:00:00Z', 'added': 4},
          {'seq': 2, 'at': '2026-11-22T09:30:00Z', 'added': 1},
        ],
      });
    });

    test('fails by the blocking violation the baseline does not hold', () {
      expect(written['verdict'], 'fail');
      expect(written['failedBecause'], ['blocking_violation']);
    });

    test('writes the baseline after the configuration changes', () {
      expect(written.keys.toList().sublist(11), [
        'suppressions',
        'configurationChanges',
        'baseline',
      ]);
    });
  });

  group('the JSON reporter', () {
    test('passes a result whose blocking violations the baseline all '
        'holds', () {
      final all = resultAgainstBaseline();
      final written = _decoded(
        ResultParts(
          files: all.files,
          violations: all.violations.skip(1).toList(),
          baseline: all.baseline,
        ).result,
      );

      expect(written['verdict'], 'pass');
      expect(written['failedBecause'], isEmpty);
    });

    test('writes `new` for every violation when a baseline was consulted '
        'that holds none of them', () {
      final all = resultAgainstBaseline();
      final written = _decoded(
        ResultParts(
          files: all.files,
          violations: all.violations,
          baseline: ResultBaseline(
            file: 'assay_baseline.json',
            size: 0,
            removedNow: 0,
            growth: const [],
            known: const [],
          ),
        ).result,
      );

      expect(
        [for (final violation in _violationsOf(written)) violation['baseline']],
        ['new', 'new', 'new'],
      );
      expect(written['baseline'], {
        'file': 'assay_baseline.json',
        'size': 0,
        'removedNow': 0,
        'growth': isEmpty,
      });
    });

    test('writes null for every violation and no baseline when none was '
        'consulted', () {
      final all = resultAgainstBaseline();
      final written = _decoded(
        ResultParts(files: all.files, violations: all.violations).result,
      );

      expect(
        [for (final violation in _violationsOf(written)) violation['baseline']],
        [null, null, null],
      );
      expect(written, isNot(contains('baseline')));
      expect(jsonObject(written['summary'])['inBaseline'], 0);
    });
  });
}
