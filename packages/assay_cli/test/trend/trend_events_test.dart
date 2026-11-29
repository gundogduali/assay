/// The events of a trend, of records written by hand: each kind fires
/// once where it should, and not where a point lacks what it is about.
library;

import 'package:assay_cli/src/trend/trend.dart';
import 'package:test/test.dart';

import '../support/snapshots.dart';

/// Each event of the trend of [records], as `<short commit> <sentence>`,
/// with `->` between what was and what is.
List<String> _eventsOf(List<Map<String, Object?>> records) => [
  for (final event in Trend.of(snapshotsOf(records)).events)
    '${event.point.shortCommit ?? event.point.day} '
        '${event.sentence(arrow: '->')}',
];

/// The changes that make a record of the gate one that failed for
/// [reasons].
Map<String, Object?> _failed(List<String> reasons) => {
  'gate': {'verdict': 'fail', 'failedBecause': reasons},
};

/// The changes that make the condition on coverage of a record of the
/// gate one of [status].
Map<String, Object?> _coverageCondition(String status) => {
  'gate': {
    'conditions': [
      {
        'metric': 'coverage',
        'on': 'overall',
        'bound': 'least',
        'threshold': 70,
        'value': 72.3,
        'status': status,
      },
    ],
  },
};

/// The changes that put a record under a configuration error, under which
/// it holds no counted part.
const Map<String, Object?> _inError = {
  'configuration': {'preset': null, 'rulesOn': 0, 'errors': 1},
  'files': removed,
  'violations': removed,
  'baseline': removed,
  'metrics': removed,
  'coverage': removed,
  'duplication': removed,
};

void main() {
  group('The events of a trend', () {
    test('are none between points that differ in nothing an event is '
        'about, and none at one point', () {
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1),
          metricsRecord('1a1a1a1', 1),
          gateRecord('2b2b2b2', 2, {
            'violations': {
              'blocking': {'new': 3},
            },
            'coverage': {'coveredLines': 800},
          }),
          metricsRecord('2b2b2b2', 2),
        ]),
        isEmpty,
      );
      expect(_eventsOf([gateRecord('1a1a1a1', 1)]), isEmpty);
    });

    test('say that the preset changed, with the rules and the limits that '
        'changed with it', () {
      expect(
        _eventsOf([
          metricsRecord('1a1a1a1', 1, {
            'configuration': {
              'preset': 'recommended',
              'rulesOn': 108,
              'rules': '1d2c3b4a59687766',
            },
            'metrics': {
              'byMetric': {
                'cognitiveComplexity': {'limit': null},
              },
            },
          }),
          metricsRecord('2b2b2b2', 2),
        ]),
        [
          '2b2b2b2 The preset changed: recommended -> strict.',
          '2b2b2b2 The rules on changed: 108 -> 147.',
          '2b2b2b2 The limit of cognitive complexity changed: none -> 15.',
        ],
      );
    });

    test('say that the rules on changed where their digest did and their '
        'number did not', () {
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1),
          gateRecord('2b2b2b2', 2, {
            'configuration': {'rules': '0000111122223333'},
          }),
        ]),
        ['2b2b2b2 The rules on changed: 147 -> 147, not all the same ones.'],
      );
    });

    test('say that the version of assay or of assay_lints changed, or both '
        'of them', () {
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1),
          gateRecord('2b2b2b2', 2, {
            'versions': {'assay': '0.2.0'},
          }),
          gateRecord('3c3c3c3', 3, {
            'versions': {'assay': '0.2.0', 'assayLints': null},
          }),
          gateRecord('4d4d4d4', 4, {
            'versions': {'assay': '0.3.0', 'assayLints': '0.3.0'},
          }),
        ]),
        [
          '2b2b2b2 The version of assay changed: 0.1.0 -> 0.2.0.',
          '3c3c3c3 The version of assay_lints changed: 0.1.0 -> none.',
          '4d4d4d4 The versions changed: assay 0.2.0 -> 0.3.0, assay_lints '
              'none -> 0.3.0.',
        ],
      );
    });

    test('take the versions of a point from its latest record that names '
        'the version of assay_lints, and pass by a point whose records ran '
        'under a configuration error and name none, so that no change of '
        'it is made up', () {
      const unresolved = {
        ..._inError,
        'versions': {'assay': '0.1.0', 'assayLints': null},
      };

      expect(
        _eventsOf([
          metricsRecord('1a1a1a1', 1),
          metricsRecord('2b2b2b2', 2),
          metricsRecord('2b2b2b2', 2, {
            ...unresolved,
            'at': inNovember(2, '10:06:00'),
          }),
          metricsRecord('3c3c3c3', 3, unresolved),
          metricsRecord('4d4d4d4', 4),
        ]),
        isEmpty,
      );
    });

    test('say that the baseline grew, between the points where the gate '
        'judged, and nothing where it shrank', () {
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1, {
            'baseline': {'size': 40},
          }),
          metricsRecord('2b2b2b2', 2),
          gateRecord('3c3c3c3', 3, {
            'baseline': {'size': 43},
          }),
          gateRecord('4d4d4d4', 4, {
            'baseline': {'size': 38},
          }),
          gateRecord('5e5e5e5', 5, {
            'baseline': {'size': 39},
          }),
        ]),
        [
          '3c3c3c3 The baseline grew by 3 entries: 40 -> 43.',
          '5e5e5e5 The baseline grew by 1 entry: 38 -> 39.',
        ],
      );
    });

    test('take a project with no baseline file for one of no entries, and '
        'pass by a point where the gate judged nothing', () {
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1, {'baseline': removed}),
          gateRecord('2b2b2b2', 2, {
            ..._inError,
            ..._failed(['configuration_error']),
          }),
          gateRecord('3c3c3c3', 3, {
            'baseline': {'size': 52},
          }),
        ]),
        [
          '2b2b2b2 The gate failed (configuration_error); it passed at '
              '1a1a1a1.',
          '3c3c3c3 The baseline grew by 52 entries: 0 -> 52.',
          '3c3c3c3 The gate passed; it failed at 2b2b2b2.',
        ],
      );
    });

    test('say that the gate failed with its reasons and passed again, '
        'between the points of the gate', () {
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1),
          metricsRecord('2b2b2b2', 2),
          gateRecord(
            '3c3c3c3',
            3,
            _failed(['blocking_violation', 'gate_condition']),
          ),
          gateRecord('4d4d4d4', 4, _failed(['blocking_violation'])),
          gateRecord('5e5e5e5', 5),
        ]),
        [
          '3c3c3c3 The gate failed (blocking_violation, gate_condition); it '
              'passed at 1a1a1a1.',
          '5e5e5e5 The gate passed; it failed at 4d4d4d4.',
        ],
      );
    });

    test('say that the gate failed on an advisory violation, where '
        'assay.gate.fail_on_advisory made it fail, with the reason as the '
        'result names it', () {
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1),
          gateRecord('2b2b2b2', 2, _failed(['advisory_violation'])),
          gateRecord('3c3c3c3', 3),
        ]),
        [
          '2b2b2b2 The gate failed (advisory_violation); it passed at '
              '1a1a1a1.',
          '3c3c3c3 The gate passed; it failed at 2b2b2b2.',
        ],
      );
    });

    test('say that a condition failed and passed again, between the points '
        'that judged it', () {
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1),
          gateRecord('2b2b2b2', 2, _coverageCondition('not_judged')),
          gateRecord('3c3c3c3', 3, _coverageCondition('failed')),
          gateRecord('4d4d4d4', 4, {
            'gate': {'conditions': <Object?>[]},
          }),
          gateRecord('5e5e5e5', 5, _coverageCondition('passed')),
        ]),
        [
          '3c3c3c3 The condition on coverage overall (at least 70%) failed; '
              'it passed at 1a1a1a1.',
          '5e5e5e5 The condition on coverage overall (at least 70%) passed; '
              'it failed at 3c3c3c3.',
        ],
      );
    });

    test('compare the configuration only between points taken under one '
        'without errors, and refer to a point at no commit by its day', () {
      expect(
        _eventsOf([
          metricsRecord('1a1a1a1', 1),
          metricsRecord('2b2b2b2', 2, _inError),
          metricsRecord('3c3c3c3', 3, {'commit': null}),
          gateRecord('4d4d4d4', 4, _failed(['blocking_violation'])),
          gateRecord('5e5e5e5', 5, {'commit': null}),
        ]),
        ['2026-11-05 The gate passed; it failed at 4d4d4d4.'],
      );
      expect(
        _eventsOf([
          gateRecord('1a1a1a1', 1, {'commit': null}),
          gateRecord('2b2b2b2', 2, _failed(['compile_error'])),
        ]),
        ['2b2b2b2 The gate failed (compile_error); it passed on 2026-11-01.'],
      );
    });
  });
}
