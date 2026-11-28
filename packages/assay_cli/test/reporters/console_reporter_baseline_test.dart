import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/results.dart';

void main() {
  const plain = ConsoleReporter();

  group('the console report of a check against a baseline', () {
    test('lists the violations the baseline does not hold, counts those it '
        'holds in the verdict, which names the command that lists them, and '
        'says what the run removed from it', () {
      final text = plain.report(resultAgainstBaseline());

      expect(titlesIn(text), ['assay check', 'Violations', 'Rules', 'x FAIL']);
      expect(rowsOfBox(text, 'Violations').skip(2), [
        'lib/new.dart  1 violation',
        'x  12:9  avoid_dynamic  blocking',
      ]);
      expect(rowsOfBox(text, 'x FAIL'), [
        '1 blocking * 0 advisory * 1 of 2 files * 2 in the baseline',
        '! 2 known violations  in the baseline * listed by '
            '`assay check --no-baseline`',
        '-> Next: fix the blocking violations, then run `assay check` again.',
        'Removed 1 entry that no longer matches from assay_baseline.json.',
      ]);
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

      expect(titlesIn(text), ['assay check', 'ok PASS']);
      expect(rowsOfBox(text, 'ok PASS'), [
        '0 blocking * 0 advisory * 0 of 2 files * 2 in the baseline',
        '! 2 known violations  in the baseline * listed by '
            '`assay check --no-baseline`',
      ]);
    });

    test('breaks the row on the known violations on a narrow page with its '
        'later lines under its text, after the mark', () {
      final text = const ConsoleReporter(
        width: 60,
      ).report(resultAgainstBaseline());

      final rows = rowsOfBox(text, 'x FAIL');
      final at = rows.indexWhere((row) => row.startsWith('! '));
      expect(rows.sublist(at, at + 2), [
        '! 2 known violations  in the baseline * listed by',
        '  `assay check --no-baseline`',
      ]);
      expectBoxesOfWidth(text, 60);
    });

    test('has no row on what the baseline holds when it holds none of '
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
      expect(rowsOfBox(text, 'x FAIL'), [
        '1 blocking * 0 advisory * 1 of 2 files',
        '-> Next: fix the blocking violations, then run `assay check` again.',
      ]);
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

      expect(rowsOfBox(text, 'ok PASS'), [
        '0 blocking * 0 advisory * 0 of 2 files',
        'Removed 3 entries that no longer match from assay_baseline.json.',
      ]);
    });

    test('draws the same rows for a terminal, and the row on what the '
        'baseline holds as a warning: the mark and the count in the colour '
        'of what makes nothing fail', () {
      const terminal = ConsoleStyle.terminal;
      final text = const ConsoleReporter(
        style: terminal,
      ).report(resultAgainstBaseline());

      expect(
        text,
        contains(
          '${terminal.red('│')} ${terminal.yellow('! 2 known violations')}  '
          'in the baseline · listed by `assay check --no-baseline` ',
        ),
      );
      expect(rowsOfBox(text, '✗ FAIL'), [
        '1 blocking · 0 advisory · 1 of 2 files · 2 in the baseline',
        '! 2 known violations  in the baseline · listed by '
            '`assay check --no-baseline`',
        '→ Next: fix the blocking violations, then run `assay check` again.',
        'Removed 1 entry that no longer matches from assay_baseline.json.',
      ]);
    });
  });
}
