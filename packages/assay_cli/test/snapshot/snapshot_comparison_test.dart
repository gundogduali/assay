/// The comparison of a run of the gate with the point of the snapshots it
/// is compared with, of results and records built by hand: the measures
/// both hold, with the numbers and the words of the trend, and the events
/// the trend finds between them.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/snapshot/snapshot_comparison.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:test/test.dart';

import '../support/comparisons.dart';
import '../support/snapshots.dart';

/// The comparison of [result] with [then], at [comparedRunPlace].
SnapshotComparison _comparison(AssayResult result, TrendPoint then) =>
    SnapshotComparison.of(then, result, comparedRunPlace);

/// Each measure of [comparison] as `<label>: <then> -> <now> (<change>)`.
List<String> _measuresOf(SnapshotComparison comparison) => [
  for (final measure in comparison.measures)
    '${measure.series.label}: ${measure.then.text} -> ${measure.now.text} '
        '(${measure.change})',
];

/// The sentence of each event of [comparison], with `->` between what was
/// and what is.
List<String> _eventsOf(SnapshotComparison comparison) => [
  for (final event in comparison.events) event.sentence(arrow: '->'),
];

void main() {
  group('The comparison of the project judgement with a snapshot', () {
    final comparison = _comparison(
      resultToCompare(ResultScope.project),
      latestPointOf([gateRecord('3f1c2ab', 20)]),
    );

    test('holds each measure both hold, in the order of the series of the '
        'trend, with its value then and now and how it moved, as the trend '
        'writes them; the verdict is no measure', () {
      expect(_measuresOf(comparison), [
        'Blocking violations: 12 -> 2 (-10)',
        'Advisory violations: 43 -> 1 (-42)',
        'Entries in the baseline: 52 -> 40 (-12)',
        'Suppressions: 15 -> 1 (-14)',
        'Line coverage: 72.3% -> 68.0% (-4.3 points)',
        'Duplicated code: 2.6% -> 5.7% (+3.1 points)',
      ]);
    });

    test('holds the events the trend finds between the point and the run, '
        'the change of the verdict among them', () {
      expect(_eventsOf(comparison), [
        'The preset changed: strict -> core.',
        'The rules on changed: 147 -> 1.',
        'The gate failed (blocking_violation, gate_condition); it passed at '
            '3f1c2ab.',
        'The condition on coverage overall (at least 70%) failed; it passed '
            'at 3f1c2ab.',
      ]);
    });

    test('names the point compared with', () {
      expect(comparison.then.shortCommit, '3f1c2ab');
      expect(comparison.then.commit?.branch, 'main');
      expect(comparison.then.day, '2026-11-20');
    });
  });

  group('The comparison of a change with a snapshot', () {
    final comparison = _comparison(
      resultToCompare(ResultScope.changed),
      latestPointOf([gateRecord('3f1c2ab', 20)]),
    );

    test('holds the measures of the whole project alone: the baseline, and '
        'the line coverage and the duplicated code overall; the violations '
        'and the suppressions are of the changed files', () {
      expect(_measuresOf(comparison), [
        'Entries in the baseline: 52 -> 40 (-12)',
        'Line coverage: 72.3% -> 68.0% (-4.3 points)',
        'Duplicated code: 2.6% -> 5.7% (+3.1 points)',
      ]);
    });

    test('holds no change of the verdict, which is that of the changed '
        'files, and the condition on coverage overall that crossed', () {
      expect(_eventsOf(comparison), [
        'The preset changed: strict -> core.',
        'The rules on changed: 147 -> 1.',
        'The condition on coverage overall (at least 70%) failed; it passed '
            'at 3f1c2ab.',
      ]);
    });
  });

  group('The comparison with a snapshot', () {
    test('holds no measure that one of the two does not hold', () {
      final comparison = _comparison(
        resultToCompare(ResultScope.project),
        latestPointOf([
          gateRecord('3f1c2ab', 20, {
            'coverage': removed,
            'gate': {'conditions': <Object?>[]},
          }),
        ]),
      );

      expect([
        for (final measure in comparison.measures) measure.series.label,
      ], isNot(contains('Line coverage')));
      expect(_eventsOf(comparison), hasLength(3));
    });

    test('of the snapshots of one commit compares with the point they make '
        'together: the gate of one, the metrics of the other', () {
      final comparison = _comparison(
        resultToCompare(ResultScope.project),
        latestPointOf([
          gateRecord('1a1a1a1', 18, {
            'baseline': {'size': 30},
          }),
          gateRecord('3f1c2ab', 20, {
            'baseline': {'size': 38},
          }),
          metricsRecord('3f1c2ab', 20),
        ]),
      );

      expect(comparison.then.shortCommit, '3f1c2ab');
      expect(comparison.then.metrics, isNotNull);
      expect(
        _measuresOf(comparison),
        contains('Entries in the baseline: 38 -> 40 (+2)'),
      );
      expect(
        _eventsOf(comparison),
        contains('The baseline grew by 2 entries: 38 -> 40.'),
      );
    });

    test('names a point at no commit by its day', () {
      final comparison = _comparison(
        resultToCompare(ResultScope.project),
        latestPointOf([
          gateRecord('3f1c2ab', 20, {'commit': null}),
        ]),
      );

      expect(comparison.then.commit, isNull);
      expect(
        _eventsOf(comparison),
        contains(
          'The gate failed (blocking_violation, gate_condition); it passed '
          'on 2026-11-20.',
        ),
      );
    });
  });
}
