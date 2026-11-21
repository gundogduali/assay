import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/results.dart';

void main() {
  const plain = ConsoleReporter();

  group('the console report of a check against a baseline', () {
    test('lists the violations the baseline does not hold, counts those it '
        'holds apart, and says what the run removed from it', () {
      expect(plain.report(resultAgainstBaseline()), '''
assay check * core * 2 rules * 2 files

lib/new.dart                             [1]
  x 12:9  avoid_dynamic

Rules
  avoid_dynamic  [x1 blocking]
    The type is dynamic.
    -> Name the type.

x FAIL  1 blocking * 0 advisory * 1 of 2 files * 2 in the baseline
  Next: fix the blocking violations, then run `assay check` again.
  Removed 1 entry that no longer matches from assay_baseline.json.
''');
    });

    test('passes when the baseline holds every blocking violation, and '
        'lists nothing', () {
      final all = resultAgainstBaseline();
      final baseline = all.baseline!;

      final text = plain.report(
        resultOf(
          preset: 'core',
          rulesOn: const ['avoid_dynamic'],
          files: all.files,
          violations: all.violations.skip(1).toList(),
          baseline: ResultBaseline(
            file: baseline.file,
            size: 2,
            removedNow: 0,
            growth: baseline.growth,
            known: baseline.known,
          ),
        ),
      );

      expect(text, '''
assay check * core * 1 rule * 2 files

ok PASS  0 blocking * 0 advisory * 0 of 2 files * 2 in the baseline
''');
    });

    test('counts the entries it removed in the plural', () {
      final all = resultAgainstBaseline();

      final text = plain.report(
        resultOf(
          files: all.files,
          baseline: ResultBaseline(
            file: 'assay_baseline.json',
            size: 0,
            removedNow: 3,
            growth: const [],
            known: const [],
          ),
        ),
      );

      expect(
        text,
        endsWith('''
ok PASS  0 blocking * 0 advisory * 0 of 2 files
  Removed 3 entries that no longer match from assay_baseline.json.
'''),
      );
    });

    test('draws the same lines for a terminal', () {
      final text = const ConsoleReporter(
        style: ConsoleStyle.terminal,
      ).report(resultAgainstBaseline());

      expect(
        withoutColour(text),
        endsWith('''
✗ FAIL  1 blocking · 0 advisory · 1 of 2 files · 2 in the baseline
  Next: fix the blocking violations, then run `assay check` again.
  Removed 1 entry that no longer matches from assay_baseline.json.
'''),
      );
    });
  });
}
