import 'package:assay/assay.dart';
import 'package:corpus_harness/corpus_harness.dart';
import 'package:test/test.dart';

import 'support/measured.dart';

void main() {
  group('a report', () {
    test('on a labelled defect of a class the rule names is a true report '
        'and needs no adjudication', () {
      final measurement = measureOne(
        labels: [label('lib/a.dart', 4, 6, 'swallowed_error')],
        reports: [report('avoid_swallowed_errors', 'lib/a.dart', 5)],
      );

      final rule = measurement.rule('avoid_swallowed_errors');
      expect(rule.reports, 1);
      expect(rule.onLabel, 1);
      expect(rule.notAdjudicated, 0);
      expect(measurement.pending, isEmpty);
    });

    test('on a labelled defect of another class needs an adjudication', () {
      final measurement = measureOne(
        labels: [label('lib/a.dart', 4, 6, 'untyped_value')],
        reports: [report('avoid_swallowed_errors', 'lib/a.dart', 5)],
      );

      final rule = measurement.rule('avoid_swallowed_errors');
      expect(rule.onLabel, 0);
      expect(rule.notAdjudicated, 1);
      expect(measurement.pending.single.report.line, 5);
    });

    test('beside a labelled defect, or in another file, needs an '
        'adjudication', () {
      final measurement = measureOne(
        labels: [label('lib/a.dart', 4, 6, 'swallowed_error')],
        reports: [
          report('avoid_swallowed_errors', 'lib/a.dart', 7),
          report('avoid_swallowed_errors', 'lib/b.dart', 5),
        ],
      );

      expect(measurement.rule('avoid_swallowed_errors').notAdjudicated, 2);
    });

    test('that covers several lines is on a label any of them touches', () {
      final measurement = measureOne(
        labels: [label('lib/a.dart', 9, 9, 'swallowed_error')],
        reports: [
          report('avoid_swallowed_errors', 'lib/a.dart', 7, endLine: 9),
        ],
      );

      expect(measurement.rule('avoid_swallowed_errors').onLabel, 1);
    });

    test('is real or false as its adjudication says, found by '
        'fingerprint', () {
      final real = report('avoid_dynamic', 'lib/a.dart', 3);
      final wrong = report('avoid_dynamic', 'lib/a.dart', 8);
      final open = report('avoid_dynamic', 'lib/a.dart', 12);
      final measurement = measureOne(
        reports: [real, wrong, open],
        adjudications: [
          adjudication(real, AdjudicationVerdict.realDefect),
          adjudication(wrong, AdjudicationVerdict.falsePositive),
        ],
      );

      final rule = measurement.rule('avoid_dynamic');
      expect(rule.adjudicatedReal, 1);
      expect(rule.adjudicatedFalse, 1);
      expect(rule.notAdjudicated, 1);
      expect(measurement.pending.single.report, open);
    });

    test('on a label stays a true report whatever an adjudication says, '
        'and the adjudication is listed as deciding nothing', () {
      final onLabel = report('avoid_dynamic', 'lib/a.dart', 3);
      final measurement = measureOne(
        labels: [label('lib/a.dart', 3, 3, 'untyped_value')],
        reports: [onLabel],
        adjudications: [
          adjudication(onLabel, AdjudicationVerdict.falsePositive),
        ],
      );

      final rule = measurement.rule('avoid_dynamic');
      expect(rule.onLabel, 1);
      expect(rule.adjudicatedFalse, 0);
      expect(measurement.unused.single.reason, UnusedReason.reportIsOnLabel);
    });
  });

  test('an adjudication whose fingerprint no report has is listed as '
      'deciding nothing', () {
    final gone = report('avoid_dynamic', 'lib/a.dart', 3);
    final measurement = measureOne(
      adjudications: [adjudication(gone, AdjudicationVerdict.realDefect)],
    );

    expect(measurement.unused.single.reason, UnusedReason.noSuchReport);
  });

  group('the false-positive rate', () {
    test('is the reports adjudicated false over all reports of the rule', () {
      final reports = [
        for (var line = 1; line <= 8; line++)
          report('avoid_dynamic', 'lib/a.dart', line),
      ];
      final measurement = measureOne(
        labels: [label('lib/a.dart', 1, 3, 'untyped_value')],
        reports: reports,
        adjudications: [
          adjudication(reports[3], AdjudicationVerdict.falsePositive),
          adjudication(reports[4], AdjudicationVerdict.falsePositive),
          adjudication(reports[5], AdjudicationVerdict.realDefect),
        ],
      );

      final rate = measurement.rule('avoid_dynamic').falsePositiveRate;
      expect(rate?.part, 2);
      expect(rate?.whole, 8);
      expect(rate?.percent, '25.0%');
    });

    test('is not defined for a rule with no report', () {
      final measurement = measureOne();

      expect(measurement.rule('avoid_dynamic').falsePositiveRate, isNull);
    });
  });

  group('the catch rate', () {
    test('is the labelled defects of the classes the rule names that the '
        'rule reports, over all of them, in every sample', () {
      final measurement = measure(
        rules: testRules,
        defectClasses: testDefectClasses,
        samples: [
          judged(
            'first',
            labels: [
              label('lib/a.dart', 1, 1, 'untyped_value'),
              label('lib/a.dart', 5, 6, 'untyped_value'),
              label('lib/a.dart', 9, 9, 'swallowed_error'),
            ],
            reports: [
              report('avoid_dynamic', 'lib/a.dart', 1),
              // A second report on the same labelled defect: the defect is
              // caught once.
              report('avoid_dynamic', 'lib/a.dart', 1).atColumn(20),
            ],
          ),
          judged(
            'second',
            labels: [label('lib/a.dart', 5, 6, 'untyped_value')],
            reports: [report('avoid_dynamic', 'lib/a.dart', 6)],
          ),
        ],
      );

      final rate = measurement.rule('avoid_dynamic').catchRate;
      expect(rate?.part, 2);
      expect(rate?.whole, 3);
      expect(rate?.percent, '66.7%');
      final other = measurement.rule('avoid_swallowed_errors').catchRate;
      expect(other?.part, 0);
      expect(other?.whole, 1);
    });

    test('does not count a report of a rule that does not name the class', () {
      final measurement = measureOne(
        labels: [label('lib/a.dart', 1, 1, 'untyped_value')],
        reports: [report('avoid_swallowed_errors', 'lib/a.dart', 1)],
      );

      expect(measurement.rule('avoid_dynamic').catchRate?.part, 0);
    });

    test('is not defined for a rule with no labelled defect of its '
        'classes', () {
      final measurement = measureOne(
        reports: [report('avoid_dynamic', 'lib/a.dart', 1)],
      );

      expect(measurement.rule('avoid_dynamic').catchRate, isNull);
    });
  });

  group('the ship gate', () {
    ShipGateVerdict gate({
      required int reports,
      Tier tier = Tier.blocking,
      int notAdjudicated = 0,
      int adjudicatedFalse = 0,
    }) => ShipGate.judge(
      tier: tier,
      reports: reports,
      notAdjudicated: notAdjudicated,
      adjudicatedFalse: adjudicatedFalse,
    );

    test('is met with every report adjudicated, 10 reports and no false '
        'positive', () {
      expect(gate(reports: 10).isMet, isTrue);
      expect(gate(reports: 10).failed, isEmpty);
    });

    test('fails on a report that lacks an adjudication', () {
      expect(gate(reports: 10, notAdjudicated: 1).failed, [
        ShipGateCondition.everyReportAdjudicated,
      ]);
    });

    test('fails on fewer than 10 reports', () {
      expect(gate(reports: 9).failed, [ShipGateCondition.enoughReports]);
      expect(gate(reports: 0).failed, [ShipGateCondition.enoughReports]);
    });

    test('lets a blocking rule have 5% false positives and no more', () {
      expect(gate(reports: 20, adjudicatedFalse: 1).isMet, isTrue);
      expect(gate(reports: 19, adjudicatedFalse: 1).failed, [
        ShipGateCondition.falsePositiveRateWithinThreshold,
      ]);
    });

    test('lets an advisory rule have 20% false positives and no more', () {
      expect(
        gate(tier: Tier.advisory, reports: 10, adjudicatedFalse: 2).isMet,
        isTrue,
      );
      expect(
        gate(tier: Tier.advisory, reports: 14, adjudicatedFalse: 3).failed,
        [ShipGateCondition.falsePositiveRateWithinThreshold],
      );
    });

    test('names every condition that fails', () {
      expect(gate(reports: 4, notAdjudicated: 1, adjudicatedFalse: 2).failed, [
        ShipGateCondition.everyReportAdjudicated,
        ShipGateCondition.enoughReports,
        ShipGateCondition.falsePositiveRateWithinThreshold,
      ]);
    });

    test('takes no account of the catch rate', () {
      final reports = [
        for (var line = 1; line <= 10; line++)
          report('avoid_dynamic', 'lib/a.dart', line),
      ];
      final measurement = measureOne(
        // Ten labelled defects that the rule misses.
        labels: [
          for (var line = 21; line <= 30; line++)
            label('lib/a.dart', line, line, 'untyped_value'),
        ],
        reports: reports,
        adjudications: [
          for (final one in reports)
            adjudication(one, AdjudicationVerdict.realDefect),
        ],
      );

      final rule = measurement.rule('avoid_dynamic');
      expect(rule.catchRate?.part, 0);
      expect(rule.shipGate.isMet, isTrue);
    });
  });
}
