/// The points and the series of a trend, of records written by hand.
library;

import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_series.dart';
import 'package:test/test.dart';

import '../support/snapshots.dart';

/// The trend of [records].
Trend _trendOf(List<Map<String, Object?>> records) =>
    Trend.of(snapshotsOf(records));

/// The text of each value of [series] in [trend], a dash where a point
/// holds none.
List<String> _valuesOf(Trend trend, TrendSeries series) => [
  for (final point in trend.points) series.valueAt(point)?.text ?? '-',
];

void main() {
  group('A trend', () {
    test('makes one point of the records of the gate and of metrics at one '
        'commit, which holds what each of them says', () {
      final trend = _trendOf([
        gateRecord('1a2b3c4', 2),
        metricsRecord('1a2b3c4', 2),
      ]);

      final point = trend.points.single;
      expect(point.shortCommit, '1a2b3c4');
      expect(point.day, '2026-11-02');
      expect(point.gate?.command, 'gate');
      expect(point.metrics?.command, 'metrics');
      expect(
        [for (final series in trend.series) series.valueAt(point)?.text],
        [
          'pass',
          '12',
          '43',
          '52',
          '15',
          '72.3%',
          '2.6%',
          '1',
          '3',
          '0',
          '0',
          '0',
          '0',
          '2.0',
        ],
      );
      expect(trend.snapshots, 2);
      expect(trend.package, 'gift_list');
      expect(trend.branches, ['main']);
    });

    test('keeps the latest record of each command where a commit was '
        'judged twice, whatever the order they were read in', () {
      final trend = _trendOf([
        gateRecord('1a2b3c4', 2, {
          'at': inNovember(2, '11:00:00'),
          'violations': {
            'blocking': {'new': 1, 'known': 12},
          },
        }),
        gateRecord('1a2b3c4', 2),
        metricsRecord('1a2b3c4', 2, {
          'metrics': {'codeLines': 15000},
        }),
        metricsRecord('1a2b3c4', 2, {
          'at': inNovember(2, '12:00:00'),
          'metrics': {'codeLines': 16000},
        }),
      ]);

      final point = trend.points.single;
      expect(_valuesOf(trend, .blocking), ['13']);
      expect(point.measured?.codeLines, 16000);
      expect(trend.snapshots, 4);
    });

    test('orders its points by the time of their commits where the moments '
        'of the records say otherwise', () {
      final trend = _trendOf([
        gateRecord('3c3c3c3', 9, {'at': inNovember(9, '08:00:00')}),
        gateRecord('1a1a1a1', 3, {'at': inNovember(20)}),
        gateRecord('2b2b2b2', 5, {'at': inNovember(21)}),
      ]);

      expect(
        [for (final point in trend.points) point.shortCommit],
        ['1a1a1a1', '2b2b2b2', '3c3c3c3'],
      );
    });

    test('makes a point alone of a record at no commit, at the moment it '
        'was taken', () {
      final trend = _trendOf([
        gateRecord('1a2b3c4', 2),
        metricsRecord('1a2b3c4', 4, {'commit': null}),
        gateRecord('9f8e7d6', 6),
      ]);

      expect(trend.points, hasLength(3));
      final alone = trend.points[1];
      expect(alone.commit, isNull);
      expect(alone.shortCommit, isNull);
      expect(alone.day, '2026-11-04');
      expect(alone.reference, 'on 2026-11-04');
      expect(trend.points.first.reference, 'at 1a2b3c4');
    });

    test('leaves a gap where a point does not hold a part, and takes a '
        'gate that judged with no baseline for one of no entries', () {
      final trend = _trendOf([
        gateRecord('1a1a1a1', 1, {'baseline': removed}),
        gateRecord('2b2b2b2', 2, {
          'configuration': {'errors': 1},
          'gate': {
            'verdict': 'fail',
            'failedBecause': ['configuration_error'],
            'conditions': <Object?>[],
          },
          'files': removed,
          'violations': removed,
          'baseline': removed,
          'coverage': removed,
          'duplication': removed,
        }),
        metricsRecord('3c3c3c3', 3),
      ]);

      expect(_valuesOf(trend, .gateStatus), ['pass', 'fail', '-']);
      expect(_valuesOf(trend, .baseline), ['0', '-', '-']);
      expect(_valuesOf(trend, .blocking), ['12', '-', '-']);
      expect(_valuesOf(trend, .coverage), ['72.3%', '-', '-']);
      expect(_valuesOf(trend, .meanCognitiveComplexity), ['-', '-', '2.0']);
      expect(trend.points[1].configuration, isNull);
    });

    test('takes the shares of the gate where both records of a point hold '
        'them, and those of metrics where the gate holds none', () {
      final trend = _trendOf([
        gateRecord('1a1a1a1', 1),
        metricsRecord('1a1a1a1', 1, {
          'coverage': {'coverableLines': 1000, 'coveredLines': 500},
        }),
        gateRecord('2b2b2b2', 2, {'coverage': removed}),
        metricsRecord('2b2b2b2', 2, {
          'coverage': {'coverableLines': 1000, 'coveredLines': 745},
        }),
      ]);

      expect(_valuesOf(trend, .coverage), ['72.3%', '74.5%']);
    });
  });

  group('A series', () {
    test('counts the values over a limit only where the metric has one', () {
      final overCognitive = TrendSeries.all.singleWhere(
        (series) => series.label == 'Cognitive complexity over limit',
      );
      final trend = _trendOf([
        metricsRecord('1a1a1a1', 1),
        metricsRecord('2b2b2b2', 2, {
          'metrics': {
            'byMetric': {
              'cognitiveComplexity': {'limit': null},
            },
          },
        }),
      ]);

      expect(_valuesOf(trend, overCognitive), ['3', '-']);
      expect([
        for (final series in TrendSeries.all) series.label,
      ], isNot(contains('Methods per class over limit')));
    });

    test('moves by its counts, and a share and a mean by the tenths they '
        'are shown with', () {
      const count = (TrendValue(40, '40'), TrendValue(38, '38'));
      const share = (TrendValue(71.0, '71.0%'), TrendValue(74.2, '74.2%'));
      const mean = (TrendValue(2.4, '2.4'), TrendValue(2.4, '2.4'));
      const verdict = (TrendValue(1, 'pass'), TrendValue(0, 'fail'));

      expect(TrendSeries.baseline.change(count.$1, count.$2), '-2');
      expect(TrendSeries.coverage.change(share.$1, share.$2), '+3.2 points');
      expect(TrendSeries.duplication.change(share.$2, share.$1), '-3.2 points');
      expect(
        TrendSeries.meanCognitiveComplexity.change(mean.$1, mean.$2),
        'no change',
      );
      expect(TrendSeries.gateStatus.change(verdict.$1, verdict.$2), isNull);
    });

    test('of the mean cognitive complexity rounds a half up, to a tenth', () {
      final trend = _trendOf([
        metricsRecord('1a1a1a1', 1, {
          'metrics': {
            'byMetric': {
              'cognitiveComplexity': {'measured': 40, 'sum': 98},
            },
          },
        }),
        metricsRecord('2b2b2b2', 2, {
          'metrics': {
            'byMetric': {
              'cognitiveComplexity': {'measured': 0, 'sum': 0},
            },
          },
        }),
      ]);

      expect(_valuesOf(trend, .meanCognitiveComplexity), ['2.5', '-']);
    });
  });
}
