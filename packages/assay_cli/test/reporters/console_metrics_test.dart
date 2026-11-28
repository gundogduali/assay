import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/metric_reports.dart';

/// Most of these tests read the form for a terminal without its colour,
/// which shows the Unicode marks, at the width of a page that is no
/// terminal; the tests of the plain form, of the colour and of other
/// widths say so.
void main() {
  const onTerminal = ConsoleReporter(style: ConsoleStyle.terminalWithoutColour);

  /// The rows of the box titled [title] in the report of [result] for a
  /// terminal without colour.
  List<String> rowsIn(AssayResult result, String title) =>
      rowsOfBox(onTerminal.report(result), title);

  group('the console reporter, given a metric report,', () {
    final result = metricReportResult();

    test('draws the head, the files not measured, the summary, then the '
        'values of each metric the highest first, each in a box, and the '
        'counts below them', () {
      expect(onTerminal.report(result), '''
╭─ assay metrics ──────────────────────────────────────────────────────────────────────────────────╮
│ Preset  strict                                                                                   │
│ Files   2                                                                                        │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Not measured ────────────────────────────────────────────────────────────────────────── 1 file ─╮
│    Line  Code                                                                                    │
│    ────────────────────────────                                                                  │
│ lib/broken.dart  not measured · 1 compile error                                                  │
│ !  1:17  return_of_invalid_type                                                                  │
│          A value of type 'String' can't be returned.                                             │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Metrics ────────────────────────────────────────────────────────────────────────────────────────╮
│ Metric                 Limit  Measured  Highest  Over limit                                      │
│ ───────────────────────────────────────────────────────────────────────────                      │
│ cyclomatic complexity     10         3       12           1                                      │
│ cognitive complexity      15         3       14           0                                      │
│ function length           40         3       80           0                                      │
│ nesting depth              3         3        2           0                                      │
│ parameter count            4         3        5           1  (1 suppressed)                      │
│ methods per class       none         1        2           -                                      │
│ file length              400         2      420           0                                      │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Cyclomatic complexity ──────────────────────────────────────── limit 10 · 1 over · 3 functions ─╮
│    Value  File                 Line  Name                                                        │
│    ────────────────────────────────────────────                                                  │
│ !     12  lib/cart.dart        5:3   Cart.total                                                  │
│        2  lib/cart.dart        40:3  Cart.add                                                    │
│        1  test/cart_test.dart  3:3   main                                                        │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Cognitive complexity ───────────────────────────────────────── limit 15 · 0 over · 3 functions ─╮
│ Value  File                 Line  Name                                                           │
│ ────────────────────────────────────────────                                                     │
│    14  lib/cart.dart        5:3   Cart.total                                                     │
│     1  lib/cart.dart        40:3  Cart.add                                                       │
│     0  test/cart_test.dart  3:3   main                                                           │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Function length ────────────────────────────────────────────── limit 40 · 0 over · 3 functions ─╮
│ No limit in test/**                                                                              │
│                                                                                                  │
│ Value  File                 Line  Name                                                           │
│ ───────────────────────────────────────────────────────────                                      │
│    80  test/cart_test.dart  3:3   main        no limit here                                      │
│    30  lib/cart.dart        5:3   Cart.total                                                     │
│     3  lib/cart.dart        40:3  Cart.add                                                       │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Nesting depth ───────────────────────────────────────────────── limit 3 · 0 over · 3 functions ─╮
│ Value  File                 Line  Name                                                           │
│ ────────────────────────────────────────────                                                     │
│     2  lib/cart.dart        5:3   Cart.total                                                     │
│     0  lib/cart.dart        40:3  Cart.add                                                       │
│     0  test/cart_test.dart  3:3   main                                                           │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Parameter count ─────────────────────────────────────────────── limit 4 · 1 over · 3 functions ─╮
│    Value  File                 Line  Name                                                        │
│    ────────────────────────────────────────────────────────                                      │
│ !      5  lib/cart.dart        40:3  Cart.add    suppressed                                      │
│        1  lib/cart.dart        5:3   Cart.total                                                  │
│        0  test/cart_test.dart  3:3   main                                                        │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ Methods per class ───────────────────────────────────────────────────────── no limit · 1 class ─╮
│ Value  File           Line  Name                                                                 │
│ ────────────────────────────────                                                                 │
│     2  lib/cart.dart  3:7   Cart                                                                 │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ File length ───────────────────────────────────────────────────── limit 400 · 0 over · 2 files ─╮
│ No limit in test/**                                                                              │
│                                                                                                  │
│ Value  File                                                                                      │
│ ─────────────────────────────────────────                                                        │
│   420  test/cart_test.dart  no limit here                                                        │
│   120  lib/cart.dart                                                                             │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
2 files measured · 1 not measured · 2 values over their limit
''');
    });

    test('draws the same boxes in ASCII characters in the plain form', () {
      final text = const ConsoleReporter().report(result);

      expect(nonAsciiIn(text), isEmpty);
      expect(
        text,
        onTerminal
            .report(result)
            .replaceAll(RegExp('[╭╮╰╯]'), '+')
            .replaceAll('─', '-')
            .replaceAll('│', '|')
            .replaceAll('·', '*'),
      );
    });

    test('draws a value over its limit in colour on a terminal, and dims '
        'what is secondary', () {
      final text = const ConsoleReporter(
        style: ConsoleStyle.terminal,
      ).report(result);

      expect(text, contains('\x1B[33m!\x1B[0m     \x1B[33m12\x1B[0m'));
      expect(text, contains('\x1B[2m(1 suppressed)\x1B[0m'));
      expect(text, contains('\x1B[2mno limit here\x1B[0m'));
      expect(withoutColour(text), onTerminal.report(result));
    });

    test('marks a value whose violation another limit rule takes over as '
        'taken over, and counts in the summary those taken over beside '
        'those suppressed', () {
      final taken = takenOverReportResult();

      expect(rowsIn(taken, 'Metrics').skip(2).take(4), [
        'cyclomatic complexity     10         3       12           2  '
            '(1 taken over)',
        'cognitive complexity      15         3       22           2  '
            '(1 suppressed)',
        'function length           40         3       20           0',
        'nesting depth              3         3        4           2  '
            '(2 taken over)',
      ]);
      expect(rowsIn(taken, 'Cyclomatic complexity').skip(2), [
        '!     12  lib/deep.dart  3:5   deep   taken over',
        '!     11  lib/deep.dart  30:3  flat',
        '       6  lib/deep.dart  45:5  quiet',
      ]);
      expect(rowsIn(taken, 'Cognitive complexity').skip(2), [
        '!     22  lib/deep.dart  3:5   deep',
        '!     16  lib/deep.dart  45:5  quiet  suppressed',
        '       1  lib/deep.dart  30:3  flat',
      ]);
      expect(rowsIn(taken, 'Nesting depth').skip(2), [
        '!      4  lib/deep.dart  3:5   deep   taken over',
        '!      4  lib/deep.dart  45:5  quiet  taken over',
        '       1  lib/deep.dart  30:3  flat',
      ]);
      expect(
        onTerminal.report(taken),
        endsWith('· 6 values over their limit\n'),
      );
    });

    test('lists every value over its limit, and as many more as make ten, '
        'and counts the values left out', () {
      final text = onTerminal.report(
        _manyFunctions([for (var count = 1; count <= 14; count++) count]),
      );
      final listed = rowsOfBox(text, 'Parameter count').skip(2).toList();

      expect(
        boxesIn(text).firstWhere((box) => box.title == 'Parameter count').right,
        'limit 4 · 10 over · 14 functions',
      );
      expect(listed, hasLength(11));
      expect(listed.first, '!     14  lib/many.dart  14:3  f14');
      expect(listed[9], '!      5  lib/many.dart  5:3   f5');
      expect(
        listed.last,
        '4 more values, listed by `assay metrics --reporter json`',
      );

      final allOver = onTerminal.report(
        _manyFunctions([for (var count = 1; count <= 12; count++) 5]),
      );
      expect(rowsOfBox(allOver, 'Parameter count').skip(2), hasLength(12));
    });

    test('breaks a name that does not fit in its column, and draws no line '
        'wider than its box', () {
      final text =
          const ConsoleReporter(
            style: ConsoleStyle.terminalWithoutColour,
            width: 60,
          ).report(
            _manyFunctions(
              [1],
              name:
                  'ARatherLongClassNameThatTakesUpTheWidth.aMethodWithALongName',
            ),
          );

      expect(rowsOfBox(text, 'Parameter count').skip(2), [
        '    1  lib/many.dart  1:3   ARatherLongClassNameThatTake',
        '                            sUpTheWidth.aMethodWithALong',
        '                            Name',
      ]);
      expect(_widths(text), everyElement(lessThanOrEqualTo(60)));
    });

    test('says what is said of a value under its row where the table would '
        'not fit the box with it after the name, and draws no line wider '
        'than its box', () {
      final narrow = const ConsoleReporter(
        style: ConsoleStyle.terminalWithoutColour,
        width: 60,
      ).report(result);

      expect(rowsOfBox(narrow, 'Parameter count').skip(2), [
        '!      5  lib/cart.dart        40:3  Cart.add',
        '          suppressed',
        '       1  lib/cart.dart        5:3   Cart.total',
        '       0  test/cart_test.dart  3:3   main',
      ]);
      expectBoxesOfWidth(narrow, 60);
    });

    test('shows a file name and a function name that carry characters a '
        'terminal would act on, and passes none of them on', () {
      final text = const ConsoleReporter().report(
        _manyFunctions([1], name: 'f\x1B[2J'),
      );

      expect(text, contains(r'lib/many.dart  1:3   f\x1B[2J'));
      expect(text, isNot(contains('\x1B')));
    });

    test('draws the line coverage after the metrics, where a coverage '
        'report was given: the total, the files the report does not list, '
        'the stale ones, and the files with the lowest share first', () {
      final text = onTerminal.report(
        metricReportResult(coverage: cartCoverage()),
      );

      expect(titlesIn(text).skip(9), ['File length', 'Line coverage']);
      expect(boxesIn(text).last.right, '68.1% · 2 files');
      expect(rowsOfBox(text, 'Line coverage'), [
        '30 of 44 coverable lines ran, by the report coverage/lcov.info',
        '1 file not in the report, counted as not run · 1 stale · 2 lines '
            'ignored',
        'Listed in the report and not measured: 1 file of the project, 2 '
            'outside it, 1 no longer there',
        '',
        'Coverage  Lines  File',
        '───────────────────────────────────────────────────',
        '    0.0%    0/4  lib/broken.dart  not in the report',
        '   75.0%  30/40  lib/cart.dart    stale',
      ]);
      expect(
        text,
        endsWith(
          '╰${'─' * 98}╯\n'
          '2 files measured · 1 not measured · 2 values over their limit\n',
        ),
      );
    });

    test('lists the ten files with the lowest share and counts the others, '
        'and leaves out a file with no coverable line', () {
      final text = onTerminal.report(
        _withCoverage([
          for (var index = 1; index <= 12; index++)
            fileCoverage(
              'lib/f$index.dart',
              coverable: 10,
              covered: index % 11,
            ),
          fileCoverage('lib/constants.dart', coverable: 0, covered: 0),
        ]),
      );
      final listed = rowsOfBox(text, 'Line coverage');

      expect(
        listed.first,
        '56 of 120 coverable lines ran, by the report '
        'lcov.info',
      );
      expect(listed.skip(4).take(4), [
        '    0.0%   0/10  lib/f11.dart',
        '   10.0%   1/10  lib/f1.dart',
        '   10.0%   1/10  lib/f12.dart',
        '   20.0%   2/10  lib/f2.dart',
      ]);
      expect(listed[13], '   80.0%   8/10  lib/f8.dart');
      expect(
        listed.last,
        '2 more files, listed by `assay metrics --reporter json`',
      );
      expect(text, isNot(contains('lib/constants.dart')));
    });

    test('says so where no file under lib/ was measured', () {
      final text = onTerminal.report(_withCoverage(const []));

      expect(boxesIn(text).last.right, 'no coverable line · 0 files');
      expect(rowsOfBox(text, 'Line coverage'), [
        'No file under lib/ was measured, by the report lcov.info',
      ]);
    });

    test('draws the duplicated code last, after the line coverage, where '
        'duplicated_code is on: the share, the lines, the regions, the '
        'blocks and the thresholds, and the files with most duplicated '
        'lines', () {
      final text = onTerminal.report(
        metricReportResult(
          coverage: cartCoverage(),
          duplication: cartDuplication(),
        ),
      );

      expect(titlesIn(text).skip(10), ['Line coverage', 'Duplication']);
      expect(boxesIn(text).last.right, '32.0% · 1 file');
      expect(rowsOfBox(text, 'Duplication'), [
        '32 of 100 code lines are duplicated, in 2 regions',
        '2 blocks of at least 100 tokens and 10 lines, sought across lib/',
        '',
        'Duplicated   Lines  File',
        '─────────────────────────────────',
        '     32.0%  32/100  lib/cart.dart',
      ]);
      expect(
        text,
        endsWith(
          '\n2 files measured · 1 not measured · 2 values over their limit\n',
        ),
      );
    });

    test('lists the ten files with most duplicated lines, of as many in the '
        'order of their paths, counts the others, leaves out a file with no '
        'duplicated line, and rounds a share up', () {
      final text = onTerminal.report(
        _withDuplication({
          for (var index = 1; index <= 12; index++)
            'lib/f${'$index'.padLeft(2, '0')}.dart': fileDuplication(
              codeLines: 2000,
              duplicated: index < 4 ? 1 : 10 * index,
            ),
          'lib/clean.dart': fileDuplication(codeLines: 40),
        }),
      );
      final listed = rowsOfBox(text, 'Duplication');

      expect(listed.take(2), [
        '723 of 24040 code lines are duplicated, in 12 regions',
        '1 block of at least 100 tokens and 10 lines, sought across lib/',
      ]);
      expect(listed.skip(5).take(2), [
        '      6.0%  120/2000  lib/f12.dart',
        '      5.5%  110/2000  lib/f11.dart',
      ]);
      expect(listed[14], '      0.1%    1/2000  lib/f01.dart');
      expect(
        listed.last,
        '2 more files, listed by `assay metrics --reporter json`',
      );
      expect(boxesIn(text).last.right, '3.1% · 13 files');
      expect(text, isNot(contains('lib/clean.dart')));
    });

    test('says so where no file under lib/ was measured for the duplicated '
        'code', () {
      final text = onTerminal.report(_withDuplication(const {}));

      expect(boxesIn(text).last.right, 'no code line · 0 files');
      expect(rowsOfBox(text, 'Duplication'), [
        'No file under lib/ was measured',
        '0 blocks of at least 100 tokens and 10 lines, sought across lib/',
      ]);
    });

    test('leaves out the box of a metric that measured nothing, such as '
        'the methods per class of a project without a class', () {
      final text = onTerminal.report(
        metricResultOf(
          MetricReport(
            limits: strictLimits,
            files: [
              FileMetrics(
                path: 'lib/functions.dart',
                fileLength: measured(3, max: 400),
                codeLines: 3,
                classes: const [],
                functions: [
                  functionWith('f', 1, [1, 0, 1, 0, 0]),
                ],
              ),
            ],
          ),
          files: const [
            ResultFile(path: 'lib/functions.dart', status: FileStatus.judged),
          ],
        ),
      );

      expect(text, isNot(contains('null')));
      expect(titlesIn(text), isNot(contains('Methods per class')));
      expect(titlesIn(text), contains('Cyclomatic complexity'));
    });

    test('says under a configuration error that nothing was measured', () {
      final text = onTerminal.report(
        metricResultOf(
          MetricReport(limits: strictLimits, files: const []),
          configurationErrors: const [
            ResultConfigurationError(
              file: 'analysis_options.yaml',
              key: 'assay.rules.max_parameters.max',
              message: 'The value is not a whole number.',
            ),
          ],
        ),
      );

      expect(text, '''
╭─ assay metrics ──────────────────────────────────────────────────────────────────────────────────╮
│ Preset  strict                                                                                   │
│ Files   0                                                                                        │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯

╭─ ✗ Configuration errors ───────────────────────────────────────────────────────────────────── 1 ─╮
│ analysis_options.yaml: assay.rules.max_parameters.max                                            │
│   The value is not a whole number.                                                               │
╰──────────────────────────────────────────────────────────────────────────────────────────────────╯
✗ 1 configuration error, nothing was measured
''');
    });

    for (final width in [60, 100, 120]) {
      for (final style in ConsoleStyle.values) {
        test('makes every line of a box as wide as its frame, $width '
            'columns, in the form ${style.name}', () {
          final text = ConsoleReporter(
            style: style,
            width: width,
          ).report(_wide());
          final inBoxes = [
            for (final line in text.split('\n'))
              if (RegExp('^(\x1B\\[[0-9]+m)*[╭│╰+|]').hasMatch(line)) line,
          ];

          expect(inBoxes, isNotEmpty);
          expect(_widths(inBoxes.join('\n')), everyElement(width));
          expect(_widths(text), everyElement(lessThanOrEqualTo(width)));
        });
      }
    }
  });
}

/// The columns each line of [text] takes on a terminal.
Iterable<int> _widths(String text) =>
    text.split('\n').map(ConsoleStyle.columnsOf);

/// A metric report with a long path, a long name, a file name of wide
/// characters and an escape code in a name, with the line coverage and the
/// duplicated code of those files.
AssayResult _wide() {
  const long =
      'lib/features/checkout/presentation/widgets/order_summary/'
      'order_summary_card_with_a_long_name.dart';
  const wide = 'lib/日本語のファイル名前_日本語のファイル名前.dart';
  return metricResultOf(
    MetricReport(
      limits: strictLimits,
      files: [
        for (final path in [long, wide])
          FileMetrics(
            path: path,
            fileLength: measured(420, max: 400),
            codeLines: 400,
            classes: [classWith('ARatherLongClassName\x1B[31m', 3, 12)],
            functions: [
              functionWith(
                'ARatherLongClassNameThatTakesUpTheWidth.aMethodWithALongName',
                5,
                [12, 20, 80, 4, 6],
              ),
            ],
          ),
      ],
      coverage: ProjectCoverage(
        report: 'coverage/lcov.info',
        files: [
          staleFile(fileCoverage(long, coverable: 40, covered: 10)),
          unlistedFile(wide, coverable: 12),
        ],
        leftOut: 3,
        outsideProject: 2,
      ),
      duplication: ReportedDuplication(
        settings: defaultCloneSettings,
        files: {
          long: fileDuplication(codeLines: 400, duplicated: 40),
          wide: fileDuplication(codeLines: 400, duplicated: 40),
        },
        blocks: 1,
      ),
    ),
    files: const [
      ResultFile(path: long, status: FileStatus.judged),
      ResultFile(path: wide, status: FileStatus.judged),
    ],
  );
}

/// A metric report of one file, `lib/many.dart`, with a function for each
/// of [parameters], named `f` and its line, or all named [name], each with
/// that many parameters.
AssayResult _manyFunctions(List<int> parameters, {String? name}) {
  final functions = [
    for (final (index, count) in parameters.indexed)
      MeasuredDeclaration(
        name: name ?? 'f${index + 1}',
        line: index + 1,
        column: 3,
        values: {Metric.parameterCount: measured(count, max: 4)},
      ),
  ];
  return metricResultOf(
    MetricReport(
      limits: strictLimits,
      files: [
        FileMetrics(
          path: 'lib/many.dart',
          fileLength: measured(parameters.length, max: 400),
          codeLines: parameters.length,
          classes: const [],
          functions: functions,
        ),
      ],
    ),
    files: const [ResultFile(path: 'lib/many.dart', status: FileStatus.judged)],
  );
}

/// A metric report of no file, with the coverage of [files] by the report
/// `lcov.info`.
AssayResult _withCoverage(List<FileCoverage> files) => metricResultOf(
  MetricReport(
    limits: strictLimits,
    files: const [],
    coverage: ProjectCoverage(
      report: 'lcov.info',
      files: files,
      leftOut: 0,
      outsideProject: 0,
    ),
  ),
);

/// A metric report of no file, with the duplication of [files], in one
/// block, under the default thresholds.
AssayResult _withDuplication(Map<String, FileDuplication> files) =>
    metricResultOf(
      MetricReport(
        limits: strictLimits,
        files: const [],
        duplication: ReportedDuplication(
          settings: defaultCloneSettings,
          files: files,
          blocks: files.isEmpty ? 0 : 1,
        ),
      ),
    );
