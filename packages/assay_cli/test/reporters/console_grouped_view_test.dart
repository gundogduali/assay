import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/results.dart';
import '../support/violations.dart';

/// The grouped view of a rule whose results name related places, as
/// `duplicated_code` does: the places its violations connect, in numbered
/// groups, each place once, in place of their rows among the violations.
void main() {
  const onTerminal = ConsoleReporter(style: ConsoleStyle.terminalWithoutColour);
  const plain = ConsoleReporter();
  const title = '! duplicated_code · advisory';

  group('the grouped view of duplicated_code', () {
    final mockup = duplicationOfTheMockup();

    test('draws the 13 regions in 11 files as 6 groups of 13 places, the '
        'largest first, each place once, a second range in a file under '
        'the first, and the how-to-fix text once at the bottom', () {
      expect(onTerminal.report(mockup), '''
╭─ assay cross-file ───────────────────────────────────────────────────────────────────────────────╮
│ Preset  strict (development variant)                                                             │
│ Checks  duplicated_code                                                                          │
│ Files   287                                                                                      │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ! duplicated_code · advisory ──────────────────────────────────────────── 6 groups · 13 places ─╮
│     File                                                                         Lines      Size │
│     ──────────────────────────────────────────────────────────────────────────────────────────── │
│  1  3 places                                                                                     │
│     lib/product/ui/widgets/button/item_detail_overflow_menu_button.dart         56–149  94 lines │
│     lib/product/ui/widgets/button/item_overflow_menu_button.dart                66–101  36 lines │
│                                                                                113–171  59 lines │
│                                                                                                  │
│  2  2 places                                                                                     │
│     lib/presentation/item_detail/view/item_detail_context.dart                   60–98  39 lines │
│     lib/presentation/list_detail/view/list_detail_context.dart                  71–109  39 lines │
│                                                                                                  │
│  3  2 places                                                                                     │
│     lib/presentation/favorites/view/favorites_view.dart                        137–171  35 lines │
│     lib/presentation/lists/widgets/lists_success_widget.dart                     28–62  35 lines │
│                                                                                                  │
│  4  2 places                                                                                     │
│     lib/presentation/create_item/widgets/create_item_body.dart                 492–522  31 lines │
│     lib/presentation/edit_item/widgets/edit_item_body.dart                      83–113  31 lines │
│                                                                                                  │
│  5  2 places in one file                                                                         │
│     lib/core/mixins/repository_mixin.dart                                        11–22  12 lines │
│                                                                                  26–37  12 lines │
│                                                                                                  │
│  6  2 places                                                                                     │
│     lib/presentation/create_item/view/create_item_context.dart                   43–52  10 lines │
│     lib/presentation/edit_item/view/edit_item_context.dart                       25–34  10 lines │
│                                                                                                  │
│ → Move the shared code into one function, widget or class, and use it from each place.           │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✓ PASS ─────────────────────────────────────────────────────────────────────────────────────────╮
│ 0 blocking · 13 advisory · 11 of 287 files                                                       │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
The cross-file pass read 298 Dart files and took 10.5 s.
''');
    });

    test('draws the same view in ASCII characters in the plain form', () {
      final rows = rowsOfBox(
        plain.report(mockup),
        '! duplicated_code * advisory',
      );

      expect(rows.sublist(2, 6), [
        ' 1  3 places',
        '    lib/product/ui/widgets/button/item_detail_overflow_menu_button.'
            'dart         56-149  94 lines',
        '    lib/product/ui/widgets/button/item_overflow_menu_button.dart'
            '                66-101  36 lines',
        '${' ' * 79}113-171  59 lines',
      ]);
      expect(
        rows.last,
        '-> Move the shared code into one function, widget or class, and use '
        'it from each place.',
      );
    });

    test('counts the groups and the places on the right of its title, and '
        'the verdict counts the violations, as before', () {
      final text = onTerminal.report(mockup);

      expect(
        boxesIn(text).firstWhere((box) => box.title == title).right,
        '6 groups · 13 places',
      );
      expect(rowsOfBox(text, '✓ PASS'), [
        '0 blocking · 13 advisory · 11 of 287 files',
      ]);
    });

    test('is the one box of the rule: the violations have no row of it, the '
        'rules no entry, and no message that names the other places is '
        'printed', () {
      final text = onTerminal.report(mockup);

      expect(titlesIn(text), ['assay cross-file', title, '✓ PASS']);
      expect(text, isNot(contains('is duplicated at')));
    });

    test('takes a copy that lies inside the region of a listed violation '
        'for that region: the region that holds the code of two others is '
        'one place', () {
      final rows = rowsOfBox(onTerminal.report(mockup), title);

      expect(
        rows.where((row) => row.contains('item_detail_overflow')),
        hasLength(1),
      );
      expect(rows.where((row) => row.contains('56–91')), isEmpty);
    });
  });

  group('the places of a grouped view', () {
    String rowsOf(AssayResult result) =>
        rowsOfBox(onTerminal.report(result), title).skip(2).join('\n');

    test('of violations that name a place in common are one group, though '
        'neither names the other', () {
      final result = ResultParts(
        violations: [
          duplicatedRegion(
            'lib/a.dart',
            1,
            10,
            copies: [(file: 'lib/b.dart', first: 1, last: 10)],
          ),
          duplicatedRegion(
            'lib/c.dart',
            1,
            1,
            copies: [(file: 'lib/b.dart', first: 1, last: 10)],
          ),
        ],
      ).result;

      expect(
        rowsOf(result),
        '''
 1  3 places
    lib/a.dart${' ' * 68}1–10  10 lines
    lib/b.dart${' ' * 68}1–10  10 lines
    lib/c.dart${' ' * 71}1    1 line

→ Move the shared code into one function, widget or class, and use it from each place.''',
      );
    });

    test('draw a place that is no listed violation as secondary text, and '
        'one the baseline knows, in the full report, with what is said of '
        'it', () {
      const terminal = ConsoleStyle.terminal;
      final known = duplicatedRegion(
        'lib/b.dart',
        5,
        16,
        copies: [(file: 'lib/a.dart', first: 1, last: 12)],
      );
      final result = ResultParts(
        files: const [
          ResultFile(path: 'lib/a.dart', status: FileStatus.judged),
          ResultFile(path: 'lib/b.dart', status: FileStatus.judged),
        ],
        violations: [
          duplicatedRegion(
            'lib/a.dart',
            1,
            12,
            copies: [(file: 'lib/b.dart', first: 5, last: 16)],
          ),
          known,
        ],
        baseline: ResultBaseline(
          file: 'assay_baseline.json',
          size: 1,
          removedNow: 0,
          growth: const [],
          known: [known.fingerprint],
        ),
      ).result;
      final coloured = const ConsoleReporter(style: terminal).report(result);

      expect(coloured, contains(terminal.dim('lib/b.dart')));
      expect(coloured, isNot(contains(terminal.dim('lib/a.dart'))));
      expect(rowsOf(result).split('\n').take(3), [
        ' 1  2 places',
        '    lib/a.dart${' ' * 68}1–12  12 lines',
        '    lib/b.dart${' ' * 68}5–16  12 lines',
      ]);
      expect(
        rowsOfBox(
          const ConsoleReporter.fullReport().report(result),
          '! duplicated_code * advisory',
        ),
        contains(
          matches(
            RegExp(r'^    lib/b\.dart +5-16  12 lines  in the baseline$'),
          ),
        ),
      );
      expect(
        rowsOfBox(onTerminal.report(result), '✓ PASS')[1],
        '! 1 known violation  in the baseline · listed by '
        '`assay check --no-baseline`',
      );
    });

    test('are those of any rule whose results name related places, and the '
        'results of a rule that name none are rows as any other', () {
      final copied = duplicatedRegion(
        'lib/a.dart',
        3,
        3,
        copies: [(file: 'lib/b.dart', first: 42, last: 42)],
      );
      final result = ResultParts(
        violations: [
          ResultViolation(
            rule: 'copied_text',
            source: copied.source,
            tier: Tier.blocking,
            file: copied.file,
            range: copied.range,
            message: copied.message,
            howToFix: 'Write it once.',
            fingerprint: copied.fingerprint,
            fixAvailable: true,
            relatedPlaces: copied.relatedPlaces,
          ),
          duplicatedIn('lib/c.dart', copies: const []),
        ],
      ).result;
      final text = onTerminal.report(result);

      expect(titlesIn(text), [
        'assay check',
        'Violations',
        '✗ copied_text · blocking',
        'Rules',
        '✗ FAIL',
      ]);
      expect(rowsOfBox(text, '✗ copied_text · blocking').skip(2), [
        ' 1  2 places',
        '    lib/a.dart${' ' * 58}3  1 line  fix available',
        '    lib/b.dart${' ' * 57}42  1 line',
        '',
        '→ Write it once.',
      ]);
      expect(
        rowsOfBox(text, 'Violations').skip(2).first,
        'lib/c.dart  1 violation',
      );
      expect(
        rowsOfBox(text, 'Rules').skip(2).first,
        startsWith('duplicated_code '),
      );
    });

    test('carry the message of a violation that holds as many related '
        'places as a result keeps, which may count more', () {
      final many = duplicatedRegion(
        'lib/a.dart',
        1,
        10,
        copies: [
          for (
            var index = 0;
            index < ResultViolation.mostRelatedPlaces;
            index++
          )
            (file: 'lib/copy_$index.dart', first: 1, last: 10),
        ],
      );
      final text = onTerminal.report(ResultParts(violations: [many]).result);

      expect(
        unbroken(rowsOfBox(text, title).join(' ')),
        contains(
          'lib/a.dart 1–10 10 lines This block of 10 lines is duplicated at '
          'lib/copy_0.dart:1-10,',
        ),
      );
    });
  });
}
