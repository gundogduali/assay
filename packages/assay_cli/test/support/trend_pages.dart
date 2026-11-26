/// The trend page of records written by hand, and readings of its parts,
/// for the tests of the page and of its charts.
library;

import 'package:assay_cli/src/snapshot/snapshot_json.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_html.dart';
import 'package:test/test.dart';

import 'markup.dart';
import 'snapshots.dart';

/// The configuration of the recommended preset, with its own rules.
const Map<String, Object?> _recommended = {
  'configuration': {
    'preset': 'recommended',
    'rules': '1111222233334444',
    'rulesOn': 109,
  },
};

/// A trend of three commits, each judged and measured: under recommended
/// on 2 November, then under strict with a baseline grown by 12 entries,
/// then with two more blocking violations, three more entries and a gate
/// that failed, also on its condition on coverage, raised from 70% to 75%;
/// a reading passed by one file.
final Trend threeCommits = Trend.of(
  snapshotsOf([
    gateRecord('1a2b3c4', 2, {
      ..._recommended,
      'baseline': {'size': 40},
      'coverage': {'coveredLines': 710},
    }),
    metricsRecord('1a2b3c4', 2, _recommended),
    gateRecord('4c3b2a1', 15),
    metricsRecord('4c3b2a1', 15),
    gateRecord('9f8e7d6', 26, {
      'gate': {
        'verdict': 'fail',
        'failedBecause': ['blocking_violation', 'gate_condition'],
        'conditions': [
          {
            'metric': 'coverage',
            'on': 'overall',
            'bound': 'least',
            'threshold': 75,
            'value': 74.2,
            'status': 'failed',
          },
        ],
      },
      'violations': {
        'blocking': {'new': 2},
      },
      'baseline': {'size': 55},
      'coverage': {'coveredLines': 742},
    }),
    metricsRecord('9f8e7d6', 26),
  ]),
  passedBy: SnapshotsPassedBy(filesSkipped: 1),
);

/// The page of [trend].
String pageOf(Trend trend) => const TrendHtml().report(trend);

/// The page of the trend of [records].
String pageOfRecords(List<Map<String, Object?>> records) =>
    pageOf(Trend.of(snapshotsOf(records)));

/// The records of the gate at [count] commits an hour apart, the first on
/// 1 November 2026, each with what [changesOf] gives for its index laid
/// over it.
List<Map<String, Object?>> hourlyGateRecords(
  int count,
  Map<String, Object?> Function(int index) changesOf,
) => [
  for (var index = 0; index < count; index++)
    gateRecord('c${'$index'.padLeft(6, '0')}', 1, {
      'commit': {
        'committedAt': timeText(
          DateTime.utc(2026, 11).add(Duration(hours: index)),
        ),
      },
      ...changesOf(index),
    }),
];

/// The text of [page] from [start] to the next [end].
String between(String page, String start, String end) {
  final from = page.indexOf(start);
  expect(from, isNonNegative, reason: start);
  return page.substring(from, page.indexOf(end, from) + end.length);
}

/// The chart of the series [label] in [page], or the figure that says no
/// point holds it.
String chartIn(String page, String label) =>
    between(page, '<figcaption>$label', '</figure>');

/// The card of the latest value of the series [label] in [page], as a
/// reader sees it.
String cardIn(String page, String label) =>
    textOf(between(page, '<h3>$label</h3>', '</article>'));

/// The path of the line of [chart], or `null` where it draws none.
String? lineOf(String chart) =>
    RegExp('<path class="line" d="([^"]*)"').firstMatch(chart)?[1];

/// How many times [pattern] stands in [text].
int countIn(String text, String pattern) => pattern.allMatches(text).length;
