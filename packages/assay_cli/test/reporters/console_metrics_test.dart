import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/file_coverage.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/project_duplication.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/metric_reports.dart';

void main() {
  group('the console reporter, given a metric report,', () {
    final result = metricReportResult();

    test('prints the files not measured, the summary, then the values of '
        'each metric the highest first, and the counts', () {
      expect(const ConsoleReporter().report(result), '''
assay metrics * strict * 2 files

lib/broken.dart                          [not measured * 1 compile error]
  ! 1:17  return_of_invalid_type
          A value of type 'String' can't be returned.

Metric                 limit  measured  highest  over limit
cyclomatic complexity     10         3       12           1
cognitive complexity      15         3       14           0
function length           40         3       80           0
nesting depth              3         3        2           0
parameter count            4         3        5  1 (1 suppressed)
methods per class       none         1        2           -
file length              400         2      420           0

Cyclomatic complexity                    [limit 10 * 1 over * 3 functions]
  ! 12  lib/cart.dart:5:3  Cart.total
     2  lib/cart.dart:40:3  Cart.add
     1  test/cart_test.dart:3:3  main

Cognitive complexity                     [limit 15 * 0 over * 3 functions]
    14  lib/cart.dart:5:3  Cart.total
     1  lib/cart.dart:40:3  Cart.add
     0  test/cart_test.dart:3:3  main

Function length                          [limit 40 * 0 over * 3 functions]
  No limit in test/**
    80  test/cart_test.dart:3:3  main  [no limit here]
    30  lib/cart.dart:5:3  Cart.total
     3  lib/cart.dart:40:3  Cart.add

Nesting depth                            [limit 3 * 0 over * 3 functions]
    2  lib/cart.dart:5:3  Cart.total
    0  lib/cart.dart:40:3  Cart.add
    0  test/cart_test.dart:3:3  main

Parameter count                          [limit 4 * 1 over * 3 functions]
  ! 5  lib/cart.dart:40:3  Cart.add  [suppressed]
    1  lib/cart.dart:5:3  Cart.total
    0  test/cart_test.dart:3:3  main

Methods per class                        [no limit * 1 class]
    2  lib/cart.dart:3:7  Cart

File length                              [limit 400 * 0 over * 2 files]
  No limit in test/**
    420  test/cart_test.dart  [no limit here]
    120  lib/cart.dart

2 files measured * 1 not measured * 2 values over their limit
''');
    });

    test('writes ASCII characters only, and no line wider than 80 columns, '
        'in the plain form', () {
      final text = const ConsoleReporter().report(result);

      expect(nonAsciiIn(text), isEmpty);
      expect(widestLine(text), lessThanOrEqualTo(80));
    });

    test('draws a value over its limit in colour and with Unicode marks on '
        'a terminal', () {
      final text = const ConsoleReporter(
        style: ConsoleStyle.terminal,
      ).report(result);

      expect(text, contains('\x1B[33m!\x1B[0m 12'));
      expect(withoutColour(text), contains('assay metrics · strict'));
    });

    test('marks a value whose violation another limit rule takes over as '
        'taken over, and counts in the summary those taken over beside '
        'those suppressed', () {
      final text = const ConsoleReporter().report(takenOverReportResult());

      expect(
        text,
        contains(
          'cyclomatic complexity     10         3       12  2 (1 taken over)\n'
          'cognitive complexity      15         3       22  2 (1 suppressed)\n'
          'function length           40         3       20           0\n'
          'nesting depth              3         3        4  2 (2 taken over)\n',
        ),
      );
      expect(_rowsUnder(text, 'Cyclomatic complexity'), [
        '  ! 12  lib/deep.dart:3:5  deep  [taken over]',
        '  ! 11  lib/deep.dart:30:3  flat',
        '     6  lib/deep.dart:45:5  quiet',
      ]);
      expect(_rowsUnder(text, 'Cognitive complexity'), [
        '  ! 22  lib/deep.dart:3:5  deep',
        '  ! 16  lib/deep.dart:45:5  quiet  [suppressed]',
        '     1  lib/deep.dart:30:3  flat',
      ]);
      expect(_rowsUnder(text, 'Nesting depth'), [
        '  ! 4  lib/deep.dart:3:5  deep  [taken over]',
        '  ! 4  lib/deep.dart:45:5  quiet  [taken over]',
        '    1  lib/deep.dart:30:3  flat',
      ]);
      expect(text, endsWith('* 6 values over their limit\n'));
    });

    test('lists every value over its limit, and as many more as make ten, '
        'and counts the values left out', () {
      final text = const ConsoleReporter().report(
        _manyFunctions([for (var count = 1; count <= 14; count++) count]),
      );
      final listed = _rowsUnder(text, 'Parameter count');

      expect(listed, hasLength(11));
      expect(listed.first, '  ! 14  lib/many.dart:14:3  f14');
      expect(listed[9], '  !  5  lib/many.dart:5:3  f5');
      expect(
        listed.last,
        '  4 more values, listed by `assay metrics --reporter json`',
      );

      final allOver = const ConsoleReporter().report(
        _manyFunctions([for (var count = 1; count <= 12; count++) 5]),
      );
      expect(_rowsUnder(allOver, 'Parameter count'), hasLength(12));
    });

    test('puts a name that does not fit beside its place on the line below '
        'it', () {
      final text = const ConsoleReporter().report(
        _manyFunctions(
          [1],
          name: 'ARatherLongClassNameThatTakesUpTheWidth.aMethodWithALongName',
        ),
      );
      final listed = _rowsUnder(text, 'Parameter count');

      expect(listed, [
        '    1  lib/many.dart:1:3',
        '       ARatherLongClassNameThatTakesUpTheWidth.aMethodWithALongName',
      ]);
      expect(widestLine(text), lessThanOrEqualTo(80));
    });

    test('shows a file name and a function name that carry characters a '
        'terminal would act on, and passes none of them on', () {
      final text = const ConsoleReporter().report(
        _manyFunctions([1], name: 'f\x1B[2J'),
      );

      expect(text, contains(r'lib/many.dart:1:3  f\x1B[2J'));
      expect(text, isNot(contains('\x1B')));
    });

    test('prints the line coverage last, where a coverage report was '
        'given: the total, the files the report does not list, the stale '
        'ones, and the files with the lowest share first', () {
      final text = const ConsoleReporter().report(
        metricReportResult(coverage: cartCoverage()),
      );

      expect(
        text,
        contains('''
File length                              [limit 400 * 0 over * 2 files]
  No limit in test/**
    420  test/cart_test.dart  [no limit here]
    120  lib/cart.dart

Line coverage                            [68.1% * 2 files]
  30 of 44 coverable lines ran, by the report coverage/lcov.info
  1 file not in the report, counted as not run * 1 stale * 2 lines ignored
  Listed in the report and not measured: 1 file of the project, 2 outside it, 1
  no longer there
     0.0%   0/4   lib/broken.dart  [not in the report]
    75.0%  30/40  lib/cart.dart  [stale]

2 files measured * 1 not measured * 2 values over their limit
'''),
      );
      expect(nonAsciiIn(text), isEmpty);
      expect(widestLine(text), lessThanOrEqualTo(80));
    });

    test('lists the ten files with the lowest share and counts the others, '
        'and leaves out a file with no coverable line', () {
      final text = const ConsoleReporter().report(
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
      final listed = _rowsUnder(text, 'Line coverage');

      expect(
        listed.first,
        '  56 of 120 coverable lines ran, by the report lcov.info',
      );
      expect(listed.skip(1).take(4), [
        '     0.0%  0/10  lib/f11.dart',
        '    10.0%  1/10  lib/f1.dart',
        '    10.0%  1/10  lib/f12.dart',
        '    20.0%  2/10  lib/f2.dart',
      ]);
      expect(listed[10], '    80.0%  8/10  lib/f8.dart');
      expect(
        listed.last,
        '  2 more files, listed by `assay metrics --reporter json`',
      );
      expect(text, isNot(contains('lib/constants.dart')));
    });

    test('says so where no file under lib/ was measured', () {
      final text = const ConsoleReporter().report(_withCoverage(const []));

      expect(
        text,
        contains(
          'Line coverage                            '
          '[no coverable line * 0 files]\n'
          '  No file under lib/ was measured, by the report lcov.info\n',
        ),
      );
    });

    test('prints the duplicated code last, after the line coverage, where '
        'duplicated_code is on: the share, the lines, the regions, the '
        'blocks and the thresholds, and the files with most duplicated '
        'lines', () {
      final text = const ConsoleReporter().report(
        metricReportResult(
          coverage: cartCoverage(),
          duplication: cartDuplication(),
        ),
      );

      expect(
        text,
        endsWith('''
    75.0%  30/40  lib/cart.dart  [stale]

Duplication                              [32.0% * 1 file]
  32 of 100 code lines are duplicated, in 2 regions
  2 blocks of at least 100 tokens and 10 lines, sought across lib/
    32.0%  32/100  lib/cart.dart

2 files measured * 1 not measured * 2 values over their limit
'''),
      );
      expect(nonAsciiIn(text), isEmpty);
      expect(widestLine(text), lessThanOrEqualTo(80));
    });

    test('lists the ten files with most duplicated lines, of as many in the '
        'order of their paths, counts the others, leaves out a file with no '
        'duplicated line, and rounds a share up', () {
      final text = const ConsoleReporter().report(
        _withDuplication({
          for (var index = 1; index <= 12; index++)
            'lib/f${'$index'.padLeft(2, '0')}.dart': fileDuplication(
              codeLines: 2000,
              duplicated: index < 4 ? 1 : 10 * index,
            ),
          'lib/clean.dart': fileDuplication(codeLines: 40),
        }),
      );
      final listed = _rowsUnder(text, 'Duplication');

      expect(listed.take(2), [
        '  723 of 24040 code lines are duplicated, in 12 regions',
        '  1 block of at least 100 tokens and 10 lines, sought across lib/',
      ]);
      expect(listed.skip(2).take(2), [
        '    6.0%  120/2000  lib/f12.dart',
        '    5.5%  110/2000  lib/f11.dart',
      ]);
      expect(listed[11], '    0.1%    1/2000  lib/f01.dart');
      expect(
        listed.last,
        '  2 more files, listed by `assay metrics --reporter json`',
      );
      expect(text, contains('[3.1% * 13 files]'));
      expect(text, isNot(contains('lib/clean.dart')));
    });

    test('says so where no file under lib/ was measured for the duplicated '
        'code', () {
      final text = const ConsoleReporter().report(_withDuplication(const {}));

      expect(
        text,
        contains(
          'Duplication                              '
          '[no code line * 0 files]\n'
          '  No file under lib/ was measured\n'
          '  0 blocks of at least 100 tokens and 10 lines, sought across lib/'
          '\n',
        ),
      );
    });

    test('leaves out the block of a metric that measured nothing, such as '
        'the methods per class of a project without a class', () {
      final text = const ConsoleReporter().report(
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
      expect(text, isNot(contains('Methods per class')));
      expect(text, contains('Cyclomatic complexity'));
    });

    test('says under a configuration error that nothing was measured', () {
      final text = const ConsoleReporter().report(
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
assay metrics * strict * 0 files

Configuration errors  [1]
  x analysis_options.yaml: assay.rules.max_parameters.max
    The value is not a whole number.

x 1 configuration error, nothing was measured
''');
    });
  });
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

/// The lines of the block of [metric] in [text], below its heading.
List<String> _rowsUnder(String text, String metric) => text
    .split('\n\n')
    .firstWhere((block) => block.startsWith(metric))
    .split('\n')
    .skip(1)
    .toList();
