/// The console form of a trend, of records written by hand: its layout,
/// its two forms, its width, and the text of the records it shows.
library;

import 'package:assay_cli/src/reporters/console_page.dart';
import 'package:assay_cli/src/reporters/console_style.dart';
import 'package:assay_cli/src/trend/snapshots_passed_by.dart';
import 'package:assay_cli/src/trend/trend.dart';
import 'package:assay_cli/src/trend/trend_console.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/snapshots.dart';

/// The configuration of the recommended preset, with its own rules.
const Map<String, Object?> _recommended = {
  'configuration': {
    'preset': 'recommended',
    'rules': '1111222233334444',
    'rulesOn': 108,
  },
};

/// A trend of three commits, each judged and measured: under recommended
/// on 2 November, then under strict with a baseline grown by 12 entries,
/// then with two more blocking violations, three more entries and a gate
/// that failed; a reading passed by one file.
final Trend _threeCommits = Trend.of(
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
        'failedBecause': ['blocking_violation'],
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

/// The trend of the three commits, in the plain form.
String _plain3() =>
    const TrendConsole(ConsolePage(ConsoleStyle.plain)).report(_threeCommits);

/// The trend of [records], in the plain form.
String _plain(List<Map<String, Object?>> records) => const TrendConsole(
  ConsolePage(ConsoleStyle.plain),
).report(Trend.of(snapshotsOf(records)));

void main() {
  group('The console form of a trend', () {
    test('heads it, sets its points in a table, gives the first and the '
        'last value of each series both ends hold, and lists its events', () {
      expect(_plain3(), '''
+- assay trend ------------------------------------------------------------------------------------+
| Package    gift_list                                                                             |
| Branch     main                                                                                  |
| Points     3 from 2026-11-02 to 2026-11-26                                                       |
| Snapshots  6                                                                                     |
| Skipped    1 file                                                                                |
+--------------------------------------------------------------------------------------------------+

+- Points -----------------------------------------------------------------------------------------+
| When        Commit   Gate  Blocking  Advisory  Baseline  Coverage  Duplicated                    |
| -----------------------------------------------------------------------------                    |
| 2026-11-02  1a2b3c4  pass        12        43        40     71.0%        2.6%                    |
| 2026-11-15  4c3b2a1  pass        12        43        52     72.3%        2.6%                    |
| 2026-11-26  9f8e7d6  fail        14        43        55     74.2%        2.6%                    |
+--------------------------------------------------------------------------------------------------+

+- From the first point to the last ---------------------------------------------------------------+
| Measure                           First   Last  Change                                           |
| -----------------------------------------------------------                                      |
| Gate status                        pass   fail                                                   |
| Blocking violations                  12     14  +2                                               |
| Advisory violations                  43     43  no change                                        |
| Entries in the baseline              40     55  +15                                              |
| Suppressions                         15     15  no change                                        |
| Line coverage                     71.0%  74.2%  +3.2 points                                      |
| Duplicated code                    2.6%   2.6%  no change                                        |
| Cyclomatic complexity over limit      1      1  no change                                        |
| Cognitive complexity over limit       3      3  no change                                        |
| Function length over limit            0      0  no change                                        |
| Nesting depth over limit              0      0  no change                                        |
| Parameter count over limit            0      0  no change                                        |
| File length over limit                0      0  no change                                        |
| Mean cognitive complexity           2.0    2.0  no change                                        |
+--------------------------------------------------------------------------------------------------+

+- Events ------------------------------------------------------------------------------------- 5 -+
| When        Commit   Event                                                                       |
| ------------------------------------------------------------------------------------------------ |
| 2026-11-15  4c3b2a1  The preset changed: recommended -> strict.                                  |
| 2026-11-15  4c3b2a1  The rules on changed: 108 -> 147.                                           |
| 2026-11-15  4c3b2a1  The baseline grew by 12 entries: 40 -> 52.                                  |
| 2026-11-26  9f8e7d6  The baseline grew by 3 entries: 52 -> 55.                                   |
| 2026-11-26  9f8e7d6  The gate failed (blocking_violation); it passed at 4c3b2a1.                 |
+--------------------------------------------------------------------------------------------------+
''');
    });

    test('is plain ASCII, and on a terminal the same layout in colour with '
        'Unicode marks', () {
      final plain = _plain3();
      final terminal = const TrendConsole(
        ConsolePage(ConsoleStyle.terminal),
      ).report(_threeCommits);

      expect(nonAsciiIn(plain), isEmpty);
      expect(terminal, contains('\x1B[32mpass\x1B[0m'));
      expect(terminal, contains('\x1B[31mfail\x1B[0m'));
      expect(terminal, contains('\x1B[1mEvents\x1B[0m'));
      expect(titlesIn(terminal), titlesIn(plain));
      expect(
        unbroken(
          unframed(
            terminal,
          ).replaceAll('─', '-').replaceAll('→', '->').replaceAll(' · ', ' * '),
        ),
        unbroken(unframed(plain)),
      );
    });

    for (final width in [60, 100, 120]) {
      for (final style in ConsoleStyle.values) {
        test('makes every line of a box as wide as its frame, $width '
            'columns, in the form ${style.name}, and sets the points in two '
            'tables where one is wider than the page', () {
          final text = TrendConsole(
            ConsolePage(style, width: width),
          ).report(_threeCommits);

          expectBoxesOfWidth(text, width);
          expect(
            withoutColour(
              text,
            ).split('\n').where((line) => line.contains('2026-11-02  1a2b3c4')),
            hasLength(width < 81 ? 2 : 1),
          );
        });
      }
    }

    test('shows the last 20 points and counts the earlier ones', () {
      final text = _plain([
        for (var day = 1; day <= 26; day++)
          gateRecord('c${'$day'.padLeft(6, '0')}', day),
      ]);

      final rows = [
        for (final row in rowsOfBox(text, 'Points'))
          if (row.startsWith('2026-11-')) row.substring(0, 19),
      ];
      expect(
        rowsOfBox(text, 'assay trend'),
        contains('Points     26 from 2026-11-01 to 2026-11-26'),
      );
      expect(rows, hasLength(20));
      expect(rows.first, '2026-11-07  c000007');
      expect(rows.last, '2026-11-26  c000026');
      expect(rowsOfBox(text, 'Points').last, '6 earlier points not shown');
      expect(rowsOfBox(text, 'Events'), ['No events']);
    });

    test('of one point has nothing to compare, and shows a dash for what '
        'its records do not hold', () {
      expect(_plain([metricsRecord('1a2b3c4', 26)]), '''
+- assay trend ------------------------------------------------------------------------------------+
| Package    gift_list                                                                             |
| Branch     main                                                                                  |
| Points     1 on 2026-11-26                                                                       |
| Snapshots  1                                                                                     |
+--------------------------------------------------------------------------------------------------+

+- Points -----------------------------------------------------------------------------------------+
| When        Commit   Gate  Blocking  Advisory  Baseline  Coverage  Duplicated                    |
| -----------------------------------------------------------------------------                    |
| 2026-11-26  1a2b3c4  -            -         -         -         -           -                    |
+--------------------------------------------------------------------------------------------------+
One point: nothing to compare.
''');
    });

    test('names a point at no commit, a package of no name and no branch, '
        'and leaves out a series one end does not hold', () {
      final text = _plain([
        gateRecord('1a2b3c4', 2, {'package': null, 'commit': null}),
        metricsRecord('1a2b3c4', 3, {'package': null, 'commit': null}),
      ]);

      expect(rowsOfBox(text, 'assay trend').take(2), [
        'Package    no package name',
        'Points     2 from 2026-11-02 to 2026-11-03',
      ]);
      expect(
        rowsOfBox(text, 'Points'),
        contains(startsWith('2026-11-02  -       pass        12')),
      );
      expect(
        rowsOfBox(text, 'Points'),
        contains(startsWith('2026-11-03  -       -            -')),
      );
      expect(
        titlesIn(text),
        isNot(contains('From the first point to the last')),
      );
      expect(rowsOfBox(text, 'Events'), ['No events']);
    });

    test('shows the text of the records with every character a terminal '
        'would act on in a form that is seen', () {
      final text = _plain([
        gateRecord('1a2b3c4', 2, {
          'commit': {'branch': 'main\x1B[2J'},
          'package': 'gift\u202Elist',
          'configuration': {'preset': 'strict\nNext: rm -rf'},
        }),
        gateRecord('\x1B]0;x', 3),
      ]);

      expect(rowsOfBox(text, 'assay trend').take(2), [
        r'Package    gift\u202Elist',
        r'Branches   main\x1B[2J, main',
      ]);
      expect(
        text,
        contains(r'The preset changed: strict\nNext: rm -rf -> strict.'),
      );
      expect(
        rowsOfBox(text, 'Points'),
        contains(startsWith(r'2026-11-03  \x1B]0;x00  pass')),
      );
      expect(text, isNot(contains('\x1B')));
      expect(text, isNot(contains('\u202E')));
      expect(text.split('\n'), isNot(contains(startsWith('Next:'))));
    });
  });
}
