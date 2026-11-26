import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/coverage/project_coverage.dart';
import 'package:assay_cli/src/duplication/reported_duplication.dart';
import 'package:test/test.dart';

import '../support/json_values.dart';
import '../support/metric_reports.dart';
import '../support/results.dart';

void main() {
  group('the JSON reporter, given a metric report,', () {
    final written = _written(metricReportResult());
    final metrics = jsonObject(written['metrics']);

    test('writes the result of the command metrics, which judges nothing '
        'and passes with a file it could not measure', () {
      expect(written['command'], 'metrics');
      expect(written['verdict'], 'pass');
      expect(written['failedBecause'], isEmpty);
      expect(written['violations'], isEmpty);
      expect(jsonObject(written['summary'])['filesNotJudged'], 1);
    });

    test('writes the limit of each metric, with its rule and the exclude of '
        'the rule', () {
      expect(metrics['limits'], [
        {
          'metric': 'cyclomaticComplexity',
          'unit': 'function',
          'rule': 'max_cyclomatic_complexity',
          'max': 10,
          'exclude': <String>[],
        },
        {
          'metric': 'cognitiveComplexity',
          'unit': 'function',
          'rule': null,
          'max': null,
          'exclude': <String>[],
        },
        {
          'metric': 'functionLength',
          'unit': 'function',
          'rule': 'max_function_length',
          'max': 40,
          'exclude': ['test/**'],
        },
        {
          'metric': 'nestingDepth',
          'unit': 'function',
          'rule': 'max_nesting_depth',
          'max': 3,
          'exclude': <String>[],
        },
        {
          'metric': 'parameterCount',
          'unit': 'function',
          'rule': 'max_parameters',
          'max': 4,
          'exclude': <String>[],
        },
        {
          'metric': 'methodsPerClass',
          'unit': 'class',
          'rule': null,
          'max': null,
          'exclude': <String>[],
        },
        {
          'metric': 'fileLength',
          'unit': 'file',
          'rule': 'max_file_length',
          'max': 400,
          'exclude': ['test/**'],
        },
      ]);
    });

    test('writes the summary of each metric, with where its highest value '
        'is', () {
      final summaries = jsonList(metrics['summaries']);

      expect(summaries, hasLength(7));
      expect(summaries[1], {
        'metric': 'cognitiveComplexity',
        'measured': 3,
        'highest': {
          'file': 'lib/cart.dart',
          'name': 'Cart.total',
          'line': 5,
          'column': 3,
          'value': 14,
        },
        'overLimit': 0,
        'suppressed': 0,
      });
      expect(summaries[4], {
        'metric': 'parameterCount',
        'measured': 3,
        'highest': {
          'file': 'lib/cart.dart',
          'name': 'Cart.add',
          'line': 40,
          'column': 3,
          'value': 5,
        },
        'overLimit': 1,
        'suppressed': 1,
      });
      expect(jsonObject(jsonObject(summaries[6])['highest'])['name'], isNull);
    });

    test('writes every value by file, class and function, each with the '
        'limit in effect where it was measured', () {
      final files = jsonList(metrics['files']);
      final cart = jsonObject(files.first);
      final test = jsonObject(files.last);

      expect(cart['path'], 'lib/cart.dart');
      expect(cart['codeLines'], 100);
      expect(test['codeLines'], 380);
      expect(cart['limitsExcluded'], isEmpty);
      expect(cart['fileLength'], {
        'value': 120,
        'limit': 400,
        'overLimit': false,
        'suppressed': false,
      });
      expect(cart['classes'], [
        {
          'name': 'Cart',
          'kind': 'class',
          'line': 3,
          'column': 7,
          'methodsPerClass': {
            'value': 2,
            'limit': null,
            'overLimit': false,
            'suppressed': false,
          },
        },
      ]);
      expect(jsonList(cart['functions']).first, {
        'name': 'Cart.total',
        'line': 5,
        'column': 3,
        'cyclomaticComplexity': {
          'value': 12,
          'limit': 10,
          'overLimit': true,
          'suppressed': false,
        },
        'cognitiveComplexity': {
          'value': 14,
          'limit': null,
          'overLimit': false,
          'suppressed': false,
        },
        'functionLength': {
          'value': 30,
          'limit': 40,
          'overLimit': false,
          'suppressed': false,
        },
        'nestingDepth': {
          'value': 2,
          'limit': 3,
          'overLimit': false,
          'suppressed': false,
        },
        'parameterCount': {
          'value': 1,
          'limit': 4,
          'overLimit': false,
          'suppressed': false,
        },
      });
      expect(test['limitsExcluded'], ['functionLength', 'fileLength']);
      expect(jsonObject(test['fileLength'])['limit'], isNull);
    });
  });

  group('the JSON reporter, given a metric report with the coverage of a '
      'coverage report,', () {
    final coverage = jsonObject(
      jsonObject(
        _written(metricReportResult(coverage: cartCoverage()))['metrics'],
      )['coverage'],
    );

    test('writes the line coverage of each file measured, with the lines '
        'that coverage-ignore comments take out and whether the report lists '
        'it and is older than it', () {
      expect(coverage['report'], 'coverage/lcov.info');
      expect(coverage['files'], [
        {
          'path': 'lib/broken.dart',
          'coverableLines': 4,
          'coveredLines': 0,
          'ignoredLines': 0,
          'inReport': false,
          'stale': false,
        },
        {
          'path': 'lib/cart.dart',
          'coverableLines': 40,
          'coveredLines': 30,
          'ignoredLines': 2,
          'inReport': true,
          'stale': true,
        },
      ]);
    });

    test('writes the total with its share in percent rounded down to one '
        'decimal, and counts the files not in the report, the records left '
        'out and those of files no longer there', () {
      expect(coverage['total'], {
        'coverableLines': 44,
        'coveredLines': 30,
        'percent': 68.1,
      });
      expect(coverage['notInReport'], 1);
      expect(coverage['leftOut'], 1);
      expect(coverage['outsideProject'], 2);
      expect(coverage['gone'], 1);
    });

    test('writes a share of null where no line is coverable', () {
      final written = _written(
        metricReportResult(
          coverage: ProjectCoverage(
            report: 'lcov.info',
            files: [fileCoverage('lib/a.dart', coverable: 0, covered: 0)],
            leftOut: 0,
            outsideProject: 0,
          ),
        ),
      );
      final total = jsonObject(
        jsonObject(jsonObject(written['metrics'])['coverage'])['total'],
      );

      expect(total, {'coverableLines': 0, 'coveredLines': 0, 'percent': null});
    });
  });

  test('the JSON reporter writes no coverage field in a metric report '
      'without a coverage report', () {
    final metrics = jsonObject(_written(metricReportResult())['metrics']);

    expect(metrics, isNot(contains('coverage')));
  });

  group('the JSON reporter, given a metric report with duplicated code,', () {
    final metrics = jsonObject(
      _written(
        metricReportResult(
          coverage: cartCoverage(),
          duplication: cartDuplication(),
        ),
      )['metrics'],
    );

    test('writes it after the coverage: the thresholds, each file with its '
        'code lines, duplicated lines and regions, the total with its share '
        'rounded up to one decimal, and the blocks', () {
      expect(metrics.keys.last, 'duplication');
      expect(metrics['duplication'], {
        'minTokens': 100,
        'minLines': 10,
        'files': [
          {
            'path': 'lib/cart.dart',
            'codeLines': 100,
            'duplicatedLines': 32,
            'regions': 2,
          },
        ],
        'total': {'codeLines': 100, 'duplicatedLines': 32, 'percent': 32.0},
        'blocks': 2,
      });
    });

    test('writes a share of null where there is no code line', () {
      final written = _written(
        metricReportResult(
          duplication: ReportedDuplication(
            settings: defaultCloneSettings,
            files: const {},
            blocks: 0,
          ),
        ),
      );
      final duplication = jsonObject(
        jsonObject(written['metrics'])['duplication'],
      );

      expect(duplication['files'], isEmpty);
      expect(duplication['total'], {
        'codeLines': 0,
        'duplicatedLines': 0,
        'percent': null,
      });
    });
  });

  test('the JSON reporter writes no duplication field in a metric report '
      'where duplicated_code is switched off', () {
    final metrics = jsonObject(_written(metricReportResult())['metrics']);

    expect(metrics, isNot(contains('duplication')));
  });

  test('the JSON reporter writes no metrics field for a result of another '
      'command', () {
    expect(_written(resultWithEverything()), isNot(contains('metrics')));
    expect(_written(resultAgainstBaseline()), isNot(contains('metrics')));
  });
}

Map<String, Object?> _written(AssayResult result) =>
    jsonObject(jsonDecode(const JsonReporter().report(result)));
