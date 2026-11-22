import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/results.dart';

void main() {
  const plain = ConsoleReporter();

  group('the console report of a check against a baseline', () {
    test('lists the violations the baseline does not hold, counts those it '
        'holds in one line below the list, which names the command that '
        'lists them, and says what the run removed from it', () {
      expect(plain.report(resultAgainstBaseline()), '''
assay check * core * 2 rules * 2 files

lib/new.dart                             [1]
  x 12:9  avoid_dynamic

! 2 known violations  in the baseline * listed by `assay check --no-baseline`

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
        'lists none', () {
      final all = resultAgainstBaseline();
      final baseline = all.baseline ?? fail('The result has no baseline.');

      final text = plain.report(
        ResultParts(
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
        ).result,
      );

      expect(text, '''
assay check * core * 1 rule * 2 files

! 2 known violations  in the baseline * listed by `assay check --no-baseline`

ok PASS  0 blocking * 0 advisory * 0 of 2 files * 2 in the baseline
''');
    });

    test('has no line on what the baseline holds when it holds none of '
        'the violations', () {
      final all = resultAgainstBaseline();
      final baseline = all.baseline ?? fail('The result has no baseline.');

      final text = plain.report(
        ResultParts(
          files: all.files,
          violations: all.violations.take(1).toList(),
          baseline: ResultBaseline(
            file: baseline.file,
            size: 0,
            removedNow: 0,
            growth: const [],
            known: const [],
          ),
        ).result,
      );

      expect(text, isNot(contains('known violation')));
      expect(
        text,
        endsWith('''
x FAIL  1 blocking * 0 advisory * 1 of 2 files
  Next: fix the blocking violations, then run `assay check` again.
'''),
      );
    });

    test('counts the entries it removed in the plural', () {
      final all = resultAgainstBaseline();

      final text = plain.report(
        ResultParts(
          files: all.files,
          baseline: ResultBaseline(
            file: 'assay_baseline.json',
            size: 0,
            removedNow: 3,
            growth: const [],
            known: const [],
          ),
        ).result,
      );

      expect(
        text,
        endsWith('''
ok PASS  0 blocking * 0 advisory * 0 of 2 files
  Removed 3 entries that no longer match from assay_baseline.json.
'''),
      );
    });

    test('draws the same lines for a terminal, and the line on what the '
        'baseline holds as a warning: the mark and the count in the colour '
        'of what makes nothing fail', () {
      final text = const ConsoleReporter(
        style: ConsoleStyle.terminal,
      ).report(resultAgainstBaseline());

      expect(
        text,
        contains(
          '\n\n\x1B[33m! 2 known violations\x1B[0m  in the baseline · listed '
          'by `assay check --no-baseline`\n\n',
        ),
      );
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
