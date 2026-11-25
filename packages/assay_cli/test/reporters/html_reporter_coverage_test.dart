/// The line coverage in the HTML metric report, where `metrics` was given a
/// coverage report: a card after those of the metrics, a column of the
/// table of the files and of its data, and how coverage is counted.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:test/test.dart';

import '../support/json_values.dart';
import '../support/markup.dart';
import '../support/metric_reports.dart';

void main() {
  group('the HTML reporter, given a metric report with coverage,', () {
    final page = _written(metricReportResult(coverage: cartCoverage()));

    test('writes one page that is well-formed markup', () {
      expect(markupProblems(page), isEmpty);
    });

    test('writes a card of the line coverage after those of the metrics: '
        'the share, the lines, the report, and what the figure leaves '
        'aside', () {
      final cards = _cardsOf(page);

      expect(cards, hasLength(Metric.values.length + 1));
      final card = cards.last;
      expect(card, contains('Line coverage'));
      expect(card, contains('68.1%30 of 44 lines ran'));
      expect(card, contains('by the reportcoverage/lcov.info'));
      expect(card, contains('Measured2 files'));
      expect(card, contains('Not in the report1'));
      expect(card, contains('Stale1'));
      expect(card, contains('Ignored lines2'));
      expect(
        card,
        contains(
          'Listed in the report and not measured: 1 file of the project, 2 '
          'outside it, 1 no longer there',
        ),
      );
    });

    test('writes the share of each file in a column of the files, marked '
        'where the report is older than the file, and empty for a file whose '
        'coverage is not measured', () {
      final heading = textOf(
        _between(page, '<table data-table="files">', '</thead>'),
      );

      expect(heading, endsWith('Coveragelines run'));
      expect(textsOf(rowsOf(page, 'files')), {
        0: ['lib/cart.dart', '120', '100', '2', '▲21 suppressed', '75.0%stale'],
        1: ['test/cart_test.dart', '420no limit here', '380', '1', '0', ''],
      });
    });

    test('holds the share of each file in the data the script sorts by', () {
      final files = jsonObject(dataOf(page)['files']);

      expect(files['columns'], [
        'file',
        'fileLength',
        'codeLines',
        'functions',
        'over',
        'coverage',
      ]);
      expect(files['rows'], [
        [0, 120, 100, 2, 2, 75.0],
        [1, 420, 380, 1, 0, null],
      ]);
    });

    test('says in the legend what the marks of coverage mean, and in the '
        'foot how coverage is counted', () {
      final legend = textOf(_between(page, '<p class="legend">', '</p>'));
      final foot = textOf(_between(page, '<footer>', '</footer>'));

      expect(legend, contains('not in the report no test loaded the file'));
      expect(legend, contains('stale the file changed after the report'));
      expect(foot, contains('Line coverage'));
      expect(foot, contains('counts as not run'));
    });
  });

  group('the HTML reporter', () {
    test('marks a file the report does not list, and writes a dash for a '
        'file that has no coverable line', () {
      final page = _written(
        metricReportResult(
          coverage: ProjectCoverage(
            report: '/tmp/<lcov>.info',
            files: [fileCoverage('lib/cart.dart', coverable: 0, covered: 0)],
            leftOut: 0,
            outsideProject: 0,
          ),
        ),
      );
      final unlisted = _written(
        metricReportResult(
          coverage: ProjectCoverage(
            report: 'lcov.info',
            files: [unlistedFile('lib/cart.dart', coverable: 3)],
            leftOut: 0,
            outsideProject: 0,
          ),
        ),
      );

      expect(markupProblems(page), isEmpty);
      expect(textsOf(rowsOf(page, 'files'))[0]?.last, '–');
      final card = _cardsOf(page).last;
      expect(card, contains('–no coverable line'));
      expect(card, contains('by the report/tmp/<lcov>.info'));
      expect(card, isNot(contains('Listed in the report')));
      expect(
        textsOf(rowsOf(unlisted, 'files'))[0]?.last,
        '0.0%not in the report',
      );
    });

    test('writes no card, no column and no data of coverage without a '
        'coverage report', () {
      final page = _written(metricReportResult());

      expect(page, isNot(contains('Line coverage')));
      expect(page, isNot(contains('not in the report')));
      expect(_cardsOf(page), hasLength(Metric.values.length));
      expect(jsonObject(dataOf(page)['files'])['columns'], [
        'file',
        'fileLength',
        'codeLines',
        'functions',
        'over',
      ]);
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
