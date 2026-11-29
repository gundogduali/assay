/// The charts of the trend page and the scale they are drawn on, of
/// records written by hand: the charts drawn and those not, the thresholds,
/// the events marked, the days under them, one point, gaps and many points.
library;

import 'dart:convert';

import 'package:assay_cli/src/trend/trend_scale.dart';
import 'package:assay_cli/src/trend/trend_series.dart';
import 'package:test/test.dart';

import '../support/markup.dart';
import '../support/snapshots.dart';
import '../support/trend_pages.dart';

/// The text of each tick of [scale].
List<String> _ticksOf(TrendScale scale) =>
    scale.ticks.map(scale.tickText).toList();

void main() {
  group('The charts of the trend page', () {
    final page = pageOf(threeCommits);

    test('draw each series but the gate status, with the threshold of a '
        'recorded condition as a dashed line and each event about the '
        'series as a mark with its sentence', () {
      final coverage = chartIn(page, 'Line coverage');

      expect(page, isNot(contains('<figcaption>Gate status')));
      for (final series in TrendSeries.all.skip(1)) {
        expect(chartIn(page, series.label), contains('<svg '));
      }
      expect(
        lineOf(coverage),
        matches(RegExp(r'^M[\d.]+ [\d.]+(?:L[\d.]+ [\d.]+){2}$')),
      );
      expect(countIn(coverage, '<circle class="dot"'), 3);
      expect(coverage, contains('<title>2026-11-02 1a2b3c4: 71.0%</title>'));
      expect(countIn(coverage, '<path class="threshold"'), 1);
      expect(
        textOf(coverage),
        contains('at least 75% at the last point that records it'),
      );
      expect(countIn(coverage, '<g class="event">'), 2);
      expect(
        textOf(coverage),
        contains(
          '2026-11-26 9f8e7d6: The condition on coverage overall (at least '
          '75%) failed; it passed at 4c3b2a1.',
        ),
      );
      expect(
        coverage,
        contains(
          '<title>2026-11-15 4c3b2a1: The preset changed: recommended → '
          'strict.\n2026-11-15 4c3b2a1: The rules on changed: 108 → 147.'
          '</title>',
        ),
      );
      expect(textOf(coverage), isNot(contains('The baseline grew')));
    });

    test('mark an event on the charts it is about', () {
      String marksOf(String label) => textOf(
        RegExp(
          '<g class="event">.*?</g>',
          dotAll: true,
        ).allMatches(chartIn(page, label)).map((match) => match[0]).join(),
      );

      expect(marksOf('Entries in the baseline'), contains('grew by 3'));
      expect(
        marksOf('Blocking violations'),
        contains('The gate failed (blocking_violation, gate_condition)'),
      );
      expect(marksOf('Duplicated code'), isNot(contains('The gate failed')));
      expect(
        countIn(chartIn(page, 'Function length over limit'), 'event">'),
        1,
      );
      expect(
        countIn(chartIn(page, 'Suppressions'), '<path class="threshold"'),
        0,
      );
      final limits = pageOfRecords([
        metricsRecord('1a2b3c4', 2),
        metricsRecord('4c3b2a1', 3, {
          'metrics': {
            'byMetric': {
              'nestingDepth': {'limit': 4},
            },
          },
        }),
      ]);
      expect(
        countIn(chartIn(limits, 'Nesting depth over limit'), 'event">'),
        1,
      );
      expect(countIn(chartIn(limits, 'File length over limit'), 'event">'), 0);
    });

    test('write under each chart the days of the first point, the last and '
        'each event where there is room', () {
      final dates = RegExp(
        '<text class="date"[^>]*>([^<]*)</text>',
      ).allMatches(chartIn(page, 'Line coverage')).map((match) => match[1]);

      expect(dates, ['2026-11-02', '2026-11-15', '2026-11-26']);
      final crowded = pageOfRecords(
        hourlyGateRecords(
          40,
          (index) => {
            'baseline': {'size': 40 + index},
          },
        ),
      );
      final days = RegExp(
        '<text class="date"[^>]*>',
      ).allMatches(chartIn(crowded, 'Entries in the baseline'));
      expect(days.length, inInclusiveRange(2, 4));
    });

    test('of one point draw a dot and no line', () {
      final one = pageOfRecords([
        gateRecord('1a2b3c4', 2),
        metricsRecord('1a2b3c4', 2),
      ]);
      final coverage = chartIn(one, 'Line coverage');

      expect(markupProblems(one), isEmpty);
      expect(coverage, isNot(contains('class="line"')));
      expect(countIn(coverage, '<circle class="dot"'), 1);
      expect(countIn(coverage, '<path class="threshold" d="M'), 1);
    });

    test('break a line where a point does not hold the series, and draw a '
        'point between two gaps as a dot, among many points too', () {
      final few = chartIn(
        pageOfRecords(
          hourlyGateRecords(
            5,
            (index) => {if (index.isEven) 'coverage': removed},
          ),
        ),
        'Line coverage',
      );
      final many = chartIn(
        pageOfRecords(
          hourlyGateRecords(
            60,
            (index) => {if (index == 30 || index == 32) 'coverage': removed},
          ),
        ),
        'Line coverage',
      );

      expect(few, isNot(contains('class="line"')));
      expect(countIn(few, '<circle class="dot"'), 2);
      expect(countIn(lineOf(many) ?? '', 'M'), 2);
      expect(countIn(many, '<circle class="dot"'), 1);
      expect(many, contains('<title>2026-11-02 c000031: 72.3%</title>'));
    });

    test('draw no chart of a series no point holds, and say so', () {
      final measured = pageOfRecords([
        metricsRecord('1a2b3c4', 2),
        metricsRecord('4c3b2a1', 3),
      ]);
      final blocking = chartIn(measured, 'Blocking violations');

      expect(markupProblems(measured), isEmpty);
      expect(blocking, isNot(contains('<svg')));
      expect(textOf(blocking), contains('No point holds it'));
      expect(chartIn(measured, 'Mean cognitive complexity'), contains('<svg'));
    });

    test('keep a page of 1,000 points under 2 MB, each of them in its '
        'table', () {
      final records = [
        for (final gate in hourlyGateRecords(
          1000,
          (index) => {
            'baseline': {'size': 40 + index ~/ 100},
            'coverage': {'coveredLines': 700 + index % 50},
          },
        )) ...[
          gate,
          laidOver(metricsRecord('0', 1), {'commit': gate['commit']}),
        ],
      ];
      final large = pageOfRecords(records);

      expect(utf8.encode(large).length, lessThan(2000000));
      expect(rowsOf(large, 'points'), hasLength(1000));
      expect(markupProblems(large), isEmpty);
      expect(
        countIn(chartIn(large, 'Line coverage'), '<circle class="dot"'),
        0,
      );
    });
  });

  group('The scale of a chart', () {
    test('runs from a round number at or below the lowest value to one at '
        'or above the highest, in steps of 1, 2 or 5 times a power of '
        'ten', () {
      expect(
        _ticksOf(
          TrendScale.of(const [
            71.0,
            72.3,
            74.2,
            70,
            75,
          ], form: SeriesForm.share),
        ),
        ['70%', '72%', '74%', '76%'],
      );
      expect(_ticksOf(TrendScale.of(const [12, 14], form: SeriesForm.count)), [
        '12',
        '13',
        '14',
      ]);
      expect(
        _ticksOf(TrendScale.of(const [2.6, 2.7], form: SeriesForm.share)),
        ['2.6%', '2.7%'],
      );
      expect(_ticksOf(TrendScale.of(const [1.8, 2.4], form: SeriesForm.mean)), [
        '1.8',
        '2.0',
        '2.2',
        '2.4',
      ]);
    });

    test('gives a series that never moves a step of room below it, down to '
        'zero, and above it', () {
      expect(_ticksOf(TrendScale.of(const [1, 1], form: SeriesForm.count)), [
        '0',
        '1',
        '2',
      ]);
      expect(_ticksOf(TrendScale.of(const [0], form: SeriesForm.count)), [
        '0',
        '1',
      ]);
      expect(_ticksOf(TrendScale.of(const [2.6], form: SeriesForm.share)), [
        '1%',
        '2%',
        '3%',
        '4%',
      ]);
    });

    test('sets the lowest tick at the foot of the box and the highest at its '
        'top, and the points across it, one alone in its middle', () {
      final scale = TrendScale.of(const [12, 14], form: SeriesForm.count);

      expect(scale.yOf(12), TrendScale.bottom);
      expect(scale.yOf(14), TrendScale.top);
      expect(TrendScale.xOf(0, 3), TrendScale.left);
      expect(TrendScale.xOf(2, 3), TrendScale.right);
      expect(TrendScale.xOf(0, 1), (TrendScale.left + TrendScale.right) / 2);
    });
  });
}
