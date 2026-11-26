import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

import '../support/json_values.dart';
import '../support/markup.dart';
import '../support/metric_reports.dart';
import '../support/results.dart';

void main() {
  group('the HTML reporter, given a metric report,', () {
    final page = _written(_named(metricReportResult()));

    test('writes one page that is well-formed markup', () {
      expect(markupProblems(page), isEmpty);
      expect(page, endsWith('</html>\n'));
    });

    test('writes the head: the title, the package, the version of assay, '
        'when it was written, the preset and the files measured', () {
      final head = textOf(_between(page, '<header>', '</header>'));

      expect(head, contains('assay metric report'));
      expect(head, contains('package cart_shop'));
      expect(head, contains('assay $assayVersion'));
      expect(head, contains('written 2026-11-23 11:05 UTC'));
      expect(head, contains('preset strict'));
      expect(head, contains('2 files measured'));
      expect(head, contains('1 not measured'));
      expect(page, contains('<title>assay metric report: cart_shop</title>'));
    });

    test('writes every function with its five values and its place, the '
        'worst first', () {
      expect(textsOf(rowsOf(page, 'functions')), {
        0: ['Cart.total', '▲12 / 10', '14', '30', '2', '1', 'lib/cart.dart:5'],
        1: [
          'Cart.add',
          '2',
          '1',
          '3',
          '0',
          '△5 / 4suppressed',
          'lib/cart.dart:40',
        ],
        2: [
          'main',
          '1',
          '0',
          '80no limit here',
          '0',
          '0',
          'test/cart_test.dart:3',
        ],
      });
      expect(rowsOf(page, 'functions').keys, [0, 1, 2]);
    });

    test('writes every class with its kind and methods, and every file with '
        'its length, its code lines, its functions and its values over a '
        'limit', () {
      expect(textsOf(rowsOf(page, 'classes')), {
        0: ['Cart', 'class', '2', 'lib/cart.dart:3'],
      });
      expect(textsOf(rowsOf(page, 'files')), {
        0: ['lib/cart.dart', '120', '100', '2', '▲21 suppressed'],
        1: ['test/cart_test.dart', '420no limit here', '380', '1', '0'],
      });
    });

    test('marks a value over its limit with a mark and its limit as text, '
        'and one a suppression silences with a mark of its own', () {
      final cells = rowsOf(page, 'functions');

      expect(cells[0]?[1], startsWith('<td class="n over"'));
      expect(cells[0]?[1], contains('&#9650;'));
      expect(cells[1]?[5], startsWith('<td class="n quiet"'));
      expect(cells[1]?[5], contains('&#9651;'));
      expect(cells[0]?[2], '<td class="n">14</td>');
      expect(cells[0]?[3], '<td class="n">30</td>');
    });

    test('writes the limit of each metric in the heading of its column and '
        'in its summary, with the paths where it is not in effect', () {
      final functions = _between(
        page,
        '<table data-table="functions">',
        '</thead>',
      );
      expect(textOf(functions), contains('Cyclomaticlimit 10'));
      expect(textOf(functions), contains('Cognitivelimit 15'));
      expect(textOf(functions), contains('Parameterslimit 4'));
      final summary = textOf(_between(page, 'class="cards"', '</section>'));
      expect(summary, contains('Methods per classno limit'));
      expect(summary, contains('Function lengthlimit 40'));
      expect(summary, contains('No limit in test/**'));
    });

    test('writes the summary of each metric: the highest value with its '
        'place, how many were measured and how many are over the limit', () {
      final cards = _between(
        page,
        'class="cards"',
        '</section>',
      ).split('<article').skip(1).map(textOf).toList();

      expect(cards, hasLength(Metric.values.length));
      expect(cards[0], contains('12highest'));
      expect(cards[0], contains('Cart.totallib/cart.dart:5'));
      expect(cards[0], contains('Measured3 functions'));
      expect(cards[0], contains('Over the limit▲1'));
      expect(cards[1], contains('Cognitive complexitylimit 15'));
      expect(cards[1], contains('14highest'));
      expect(cards[4], contains('Over the limit▲1 (△1 suppressed)'));
      expect(cards[5], contains('Measured1 class'));
      expect(cards[6], contains('420highest'));
      expect(cards[6], contains('test/cart_test.dart'));
    });

    test('lists the files not measured with their compile errors, and how '
        'each metric is counted with its limit rule', () {
      final notMeasured = textOf(
        _between(page, 'id="not-measured"', '</section>'),
      );
      expect(notMeasured, contains('lib/broken.dart'));
      expect(notMeasured, contains('1:17 return_of_invalid_type'));
      final foot = textOf(_between(page, '<footer>', '</footer>'));
      for (final metric in Metric.values) {
        expect(foot, contains(metric.limitRule ?? 'no limit rule'));
      }
      expect(foot, contains('assay check and assay gate report'));
    });

    test('holds the data the script sorts by, a row of it for each row of '
        'the tables by the index the row carries', () {
      final data = dataOf(page);
      final functions = jsonObject(data['functions']);

      expect(data['paths'], ['lib/cart.dart', 'test/cart_test.dart']);
      expect(functions['columns'], [
        'file',
        'name',
        'cyclomaticComplexity',
        'cognitiveComplexity',
        'functionLength',
        'nestingDepth',
        'parameterCount',
      ]);
      expect(functions['rows'], [
        [0, 'Cart.total', 12, 14, 30, 2, 1],
        [0, 'Cart.add', 2, 1, 3, 0, 5],
        [1, 'main', 1, 0, 80, 0, 0],
      ]);
      expect(jsonObject(data['classes'])['rows'], [
        [0, 'Cart', 'class', 2],
      ]);
      expect(jsonObject(data['files'])['rows'], [
        [0, 120, 100, 2, 2],
        [1, 420, 380, 1, 0],
      ]);
    });

    test('refers to no outside address, and lets only its own style and '
        'script apply, by their hashes', () {
      expect(_outsideAddresses(page), isEmpty);
      final style = _contentOf(page, '<style>', '</style>');
      final script = _contentOf(page, '<script>', '</script>');

      expect(page, contains("default-src 'none'"));
      expect(page, contains("style-src '${_hashOf(style)}'"));
      expect(page, contains("script-src '${_hashOf(script)}'"));
    });
  });

  group('the HTML reporter', () {
    test('writes every name and path from the project so that none of them '
        'starts markup, ends the data or reads differently', () {
      const name = '</script><!--<b onclick="x">&amp;\'';
      const path = 'lib/<img src=x>&"\'.dart';
      final page = _written(_resultWithNames(name, path));

      expect(markupProblems(page), isEmpty);
      expect(page, isNot(contains('<b onclick')));
      expect(page, isNot(contains('<img')));
      expect(_outsideAddresses(page), isEmpty);
      expect(textsOf(rowsOf(page, 'functions'))[0]?.first, name);
      expect(textsOf(rowsOf(page, 'functions'))[0]?.last, '$path:2');
      expect(textsOf(rowsOf(page, 'classes'))[0]?.first, name);
      expect(dataOf(page)['paths'], [path]);
      expect(jsonList(jsonObject(dataOf(page)['functions'])['rows'])[0], [
        0,
        name,
        1,
        0,
        1,
        0,
        0,
      ]);
      expect(
        page,
        contains('<title>assay metric report: &lt;/script&gt;&lt;!--'),
      );
    });

    test('writes a character a terminal acts on in a form that is seen', () {
      final page = _written(
        _resultWithNames('a\u001B[2Jb', 'lib/c\u202Ed.dart'),
      );

      expect(page, isNot(contains('\u001B')));
      expect(page, isNot(contains('\u202E')));
      expect(textsOf(rowsOf(page, 'functions'))[0]?.first, r'a\x1B[2Jb');
    });

    test('holds in its data each name and path in the form the page shows '
        'it, so that the filter finds a row by what it shows', () {
      final data = dataOf(
        _written(_resultWithNames('a\u001B[2Jb', 'lib/new\nline\u202E.dart')),
      );

      expect(data['paths'], [r'lib/new\nline\u202E.dart']);
      expect(jsonList(jsonObject(data['functions'])['rows'])[0], [
        0,
        r'a\x1B[2Jb',
        1,
        0,
        1,
        0,
        0,
      ]);
      expect(jsonList(jsonObject(data['classes'])['rows'])[0], [
        0,
        r'a\x1B[2Jb',
        'class',
        1,
      ]);
    });

    test('marks a value whose violation another limit rule takes over with '
        'the hollow mark, its limit and the word, names the rule that takes '
        'it over, counts the values taken over in the summary and among the '
        'values of each file over a limit, and explains the mark in the '
        'legend', () {
      final page = _written(takenOverReportResult());
      final cells = rowsOf(page, 'functions');
      final cards = _between(
        page,
        'class="cards"',
        '</section>',
      ).split('<article').skip(1).map(textOf).toList();

      expect(markupProblems(page), isEmpty);
      expect(textsOf(cells)[0], [
        'deep',
        '△12 / 10taken over',
        '▲22 / 15',
        '20',
        '△4 / 3taken over',
        '1',
        'lib/deep.dart:3',
      ]);
      expect(
        cells[0]?[1],
        startsWith(
          '<td class="n quiet" title="over its '
          'limit of 10; the violation of max_cognitive_complexity at the '
          'function takes it over">',
        ),
      );
      expect(cells[0]?[1], contains('&#9651;'));
      expect(textsOf(cells)[2]?[2], '△16 / 15suppressed');
      expect(textsOf(cells)[2]?[4], '△4 / 3taken over');
      expect(cards[0], contains('Over the limit▲2 (△1 taken over)'));
      expect(cards[1], contains('Over the limit▲2 (△1 suppressed)'));
      expect(cards[3], contains('Over the limit▲2 (△2 taken over)'));
      expect(
        textsOf(rowsOf(page, 'files'))[0]?[4],
        '▲61 suppressed3 taken over',
      );
      expect(
        textOf(_between(page, '<p class="legend">', '</p>')),
        contains(
          '△ 72 / 60taken over over its limit, taken over by the violation '
          'of another limit rule at the function',
        ),
      );
    });

    test('writes a project with no limits: every metric says it has none, '
        'and no value is marked', () {
      final page = _written(
        metricResultOf(
          MetricReport(
            limits: [for (final metric in Metric.values) MetricLimit(metric)],
            files: [
              FileMetrics(
                path: 'lib/a.dart',
                fileLength: measured(900),
                codeLines: 800,
                classes: [classWith('A', 1, 30)],
                functions: [
                  MeasuredDeclaration(
                    name: 'a',
                    line: 2,
                    column: 1,
                    values: {
                      for (final metric in Metric.of(MetricUnit.function))
                        metric: measured(99),
                    },
                  ),
                ],
              ),
            ],
          ),
          files: const [
            ResultFile(path: 'lib/a.dart', status: FileStatus.judged),
          ],
        ),
      );

      expect(markupProblems(page), isEmpty);
      expect(textsOf(rowsOf(page, 'functions')), {
        0: ['a', '99', '99', '99', '99', '99', 'lib/a.dart:2'],
      });
      expect(textsOf(rowsOf(page, 'files')), {
        0: ['lib/a.dart', '900', '800', '1', '0'],
      });
      expect(page, isNot(contains('class="n over"')));
      expect(page, isNot(contains('no limit here</span></td>')));
      final cards = textOf(_between(page, 'class="cards"', '</section>'));
      expect('no limit'.allMatches(cards), hasLength(Metric.values.length));
    });

    test('writes an empty project: nothing measured in the summary and in '
        'each table', () {
      final page = _written(
        metricResultOf(MetricReport(limits: strictLimits, files: const [])),
      );

      expect(markupProblems(page), isEmpty);
      expect(page, contains('0</b> files measured'));
      expect(
        'nothing measured'.allMatches(page),
        hasLength(Metric.values.length),
      );
      expect('Nothing was measured.'.allMatches(page), hasLength(3));
      expect(page, isNot(contains('<table')));
      expect(page, isNot(contains('id="not-measured"')));
    });

    test('writes, under a configuration error, the errors and no summary '
        'and no table', () {
      final page = _written(
        metricResultOf(
          MetricReport(limits: strictLimits, files: const []),
          configurationErrors: const [
            ResultConfigurationError(
              file: 'analysis_options.yaml',
              key: 'assay.rules.max_parameters.max',
              message: 'The limit is not a <number>.',
            ),
          ],
        ),
      );

      expect(markupProblems(page), isEmpty);
      final errors = textOf(_between(page, 'class="errors"', '</section>'));
      expect(errors, contains('Nothing was measured'));
      expect(
        errors,
        contains(
          'analysis_options.yaml assay.rules.max_parameters.max: The limit '
          'is not a <number>.',
        ),
      );
      expect(page, isNot(contains('class="cards"')));
      expect(page, isNot(contains('<table')));
    });

    test('says that the given paths were measured when it was given paths, '
        'and names no package where there is none', () {
      final result = metricReportResult();
      final page = _written(
        AssayResult(
          command: result.command,
          scope: ResultScope.paths,
          configuration: result.configuration,
          files: result.files,
          compileErrors: result.compileErrors,
          violations: const [],
          hiddenViolations: const [],
          suppressions: const [],
          metrics: MetricReport(
            limits: strictLimits,
            files: result.metrics?.files ?? const [],
          ),
        ),
      );

      expect(page, contains('files measured in the given paths'));
      expect(page, isNot(contains('package <b>')));
      expect(page, contains('<title>assay metric report</title>'));
    });

    test('writes the time with its offset from UTC', () {
      final local = DateTime(2026, 11, 23, 14, 5);
      final offset = local.timeZoneOffset;
      final hours = '${offset.inHours.abs()}'.padLeft(2, '0');
      final minutes = '${offset.inMinutes.abs() % 60}'.padLeft(2, '0');
      final zone = offset == Duration.zero
          ? 'UTC'
          : 'UTC${offset.isNegative ? '-' : '+'}$hours:$minutes';

      expect(
        _written(_named(metricReportResult()), at: local),
        contains('2026-11-23 14:05 $zone'),
      );
    });

    test('gives the time to the machine as a global date and time: to the '
        'millisecond, with its offset from UTC', () {
      final local = DateTime(2026, 11, 23, 14, 5, 9, 123, 456);
      final offset = local.timeZoneOffset;
      final hours = '${offset.inHours.abs()}'.padLeft(2, '0');
      final minutes = '${offset.inMinutes.abs() % 60}'.padLeft(2, '0');
      final zone = offset == Duration.zero
          ? 'Z'
          : '${offset.isNegative ? '-' : '+'}$hours:$minutes';

      expect(
        _written(_named(metricReportResult()), at: local),
        contains('<time datetime="2026-11-23T14:05:09.123$zone">'),
      );
      expect(
        _written(
          _named(metricReportResult()),
          at: DateTime.utc(2026, 11, 23, 11, 5, 9, 7, 999),
        ),
        contains('<time datetime="2026-11-23T11:05:09.007Z">'),
      );
    });

    test('is held to a check of markup that finds an element left open, '
        'a stray <, a stray & and a script that ends early', () {
      const head = '<!DOCTYPE html>\n';
      expect(markupProblems('$head<p><b>x</p>'), isNotEmpty);
      expect(markupProblems('$head<p>a < b</p>'), isNotEmpty);
      expect(markupProblems('$head<p>a & b</p>'), isNotEmpty);
      expect(
        markupProblems('$head<script>"</script><!--"</script>'),
        isNotEmpty,
      );
      expect(markupProblems('$head<p title="a">a &amp; b<wbr></p>'), isEmpty);
    });

    test('writes the metric report only: a result without metrics is no '
        'input of it', () {
      expect(
        () => HtmlReporter().report(resultWithEverything()),
        throwsArgumentError,
      );
    });
  });
}

final _writtenAt = DateTime.utc(2026, 11, 23, 11, 5);

/// [result] as the HTML reporter writes it at [at].
String _written(AssayResult result, {DateTime? at}) =>
    HtmlReporter(clock: () => at ?? _writtenAt).report(result);

/// [result], a result of the metric report, with the package `cart_shop`.
AssayResult _named(AssayResult result) => AssayResult(
  command: result.command,
  scope: result.scope,
  configuration: result.configuration,
  files: result.files,
  compileErrors: result.compileErrors,
  violations: result.violations,
  hiddenViolations: result.hiddenViolations,
  suppressions: result.suppressions,
  metrics: MetricReport(
    limits: result.metrics?.limits ?? const [],
    files: result.metrics?.files ?? const [],
    package: 'cart_shop',
  ),
);

/// The result of a report of one file at [path] with one class and one
/// function, both named [name], in the package named [name].
AssayResult _resultWithNames(String name, String path) => metricResultOf(
  MetricReport(
    limits: strictLimits,
    package: name,
    files: [
      FileMetrics(
        path: path,
        fileLength: measured(3, max: 400),
        codeLines: 3,
        classes: [classWith(name, 1, 1)],
        functions: [
          functionWith(name, 2, [1, 0, 1, 0, 0]),
        ],
      ),
    ],
  ),
  files: [ResultFile(path: path, status: FileStatus.judged)],
);

/// The text of [page] between [start] and the next [end].
String _contentOf(String page, String start, String end) {
  final from = page.indexOf(start) + start.length;
  return page.substring(from, page.indexOf(end, from));
}

/// The text of [page] from [start] to the next [end].
String _between(String page, String start, String end) {
  final from = page.indexOf(start);
  return page.substring(from, page.indexOf(end, from) + end.length);
}

/// Every place in [page] that names an address outside it: a scheme of an
/// address, an attribute that loads or links to something other than an
/// anchor of the page, a style that loads a file.
List<String> _outsideAddresses(String page) => [
  for (final pattern in [
    RegExp(r'\b(?:https?|ftp|file|wss?):\/\/', caseSensitive: false),
    RegExp(r'\b(?:data|javascript|blob):\S', caseSensitive: false),
    RegExp(r'\b(?:src|href|action|srcset|poster|xlink:href)\s*=\s*"(?!#)'),
    RegExp(r'url\s*\(', caseSensitive: false),
    RegExp('@import', caseSensitive: false),
    RegExp(r'//[a-z0-9-]+\.[a-z]', caseSensitive: false),
  ])
    ...pattern.allMatches(page).map((match) => match[0] ?? ''),
];

String _hashOf(String text) =>
    'sha256-${base64.encode(sha256.convert(utf8.encode(text)).bytes)}';
