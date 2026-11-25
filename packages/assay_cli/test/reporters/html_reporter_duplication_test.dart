/// The code lines and the duplicated code in the HTML metric report: a
/// column of the code lines of every file, and where `duplicated_code` is
/// on a card after those of the metrics and the coverage, a column of the
/// table of the files and of its data, and how both are counted.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:test/test.dart';

import '../support/json_values.dart';
import '../support/markup.dart';
import '../support/metric_reports.dart';

void main() {
  group('the HTML reporter, given a metric report with duplicated code,', () {
    final page = _written(
      metricReportResult(
        coverage: cartCoverage(),
        duplication: cartDuplication(),
      ),
    );

    test('writes one page that is well-formed markup', () {
      expect(markupProblems(page), isEmpty);
    });

    test('writes a card of the duplicated code after that of the line '
        'coverage: the share, the lines, the files, the regions, the blocks '
        'and the thresholds', () {
      final cards = _cardsOf(page);

      expect(cards, hasLength(Metric.values.length + 2));
      expect(cards[cards.length - 2], contains('Line coverage'));
      final card = cards.last;
      expect(card, contains('Duplication'));
      expect(card, contains('32.0%32 of 100 code lines duplicated'));
      expect(card, contains('Measured1 file'));
      expect(card, contains('Regions2'));
      expect(card, contains('Blocks2'));
      expect(card, contains('Smallest block100 tokens, 10 lines'));
    });

    test('writes the code lines and the duplicated lines of each file in '
        'columns of the files, the duplicated lines empty for a file the '
        'detection does not read', () {
      final heading = textOf(
        _between(page, '<table data-table="files">', '</thead>'),
      );

      expect(heading, contains('Lineslimit 400Code lines'));
      expect(heading, endsWith('Coveragelines runDuplicatedlines'));
      expect(textsOf(rowsOf(page, 'files')), {
        0: [
          'lib/cart.dart',
          '120',
          '100',
          '2',
          '▲21 suppressed',
          '75.0%stale',
          '32',
        ],
        1: ['test/cart_test.dart', '420no limit here', '380', '1', '0', '', ''],
      });
      expect(
        rowsOf(page, 'files')[0]?.last,
        contains('title="32 of 100 code lines duplicated (32.0%)"'),
      );
    });

    test('holds the code lines and the duplicated lines of each file in the '
        'data the script sorts by, none for a file the detection does not '
        'read', () {
      final files = jsonObject(dataOf(page)['files']);

      expect(files['columns'], [
        'file',
        'fileLength',
        'codeLines',
        'functions',
        'over',
        'coverage',
        'duplication',
      ]);
      expect(files['rows'], [
        [0, 120, 100, 2, 2, 75.0, 32],
        [1, 420, 380, 1, 0, null, null],
      ]);
    });

    test('says in the foot how code lines and duplicated code are '
        'counted', () {
      final foot = textOf(_between(page, '<footer>', '</footer>'));

      expect(foot, contains('Code linesPer file: the lines a token'));
      expect(foot, contains('Duplication duplicated_code'));
      expect(foot, contains('The share is rounded up.'));
    });
  });

  group('the HTML reporter', () {
    test('writes a dash where no code line was read for duplicated '
        'code', () {
      final page = _written(
        metricReportResult(
          duplication: ReportedDuplication(
            settings: defaultCloneSettings,
            files: const {},
            blocks: 0,
          ),
        ),
      );

      expect(markupProblems(page), isEmpty);
      expect(_cardsOf(page).last, contains('–no code line'));
      expect(textsOf(rowsOf(page, 'files'))[0]?.last, '');
    });

    test('writes the code lines of each file, and no card, no column and no '
        'data of duplicated code, where duplicated_code is switched off', () {
      final page = _written(metricReportResult());

      expect(page, isNot(contains('Duplicat')));
      expect(_cardsOf(page), hasLength(Metric.values.length));
      expect(jsonObject(dataOf(page)['files'])['columns'], [
        'file',
        'fileLength',
        'codeLines',
        'functions',
        'over',
      ]);
      expect(
        textOf(_between(page, '<footer>', '</footer>')),
        contains('Code lines'),
      );
    });
  });
}

/// [result] as the HTML reporter writes it.
String _written(AssayResult result) =>
    HtmlReporter(clock: () => DateTime.utc(2026, 11, 25, 9)).report(result);

/// The text of each card of the summary of [page], in order.
List<String> _cardsOf(String page) => _between(
  page,
  'class="cards"',
  '</section>',
).split('<article').skip(1).map(textOf).toList();

/// The text of [page] from [start] to the next [end].
String _between(String page, String start, String end) {
  final from = page.indexOf(start);
  return page.substring(from, page.indexOf(end, from) + end.length);
}
