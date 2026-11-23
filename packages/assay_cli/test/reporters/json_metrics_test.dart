import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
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

      expect(summaries, hasLength(6));
      expect(summaries[3], {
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
      expect(jsonObject(jsonObject(summaries[5])['highest'])['name'], isNull);
    });

    test('writes every value by file, class and function, each with the '
        'limit in effect where it was measured', () {
      final files = jsonList(metrics['files']);
      final cart = jsonObject(files.first);
      final test = jsonObject(files.last);

      expect(cart['path'], 'lib/cart.dart');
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

  test('the JSON reporter writes no metrics field for a result of another '
      'command', () {
    expect(_written(resultWithEverything()), isNot(contains('metrics')));
    expect(_written(resultAgainstBaseline()), isNot(contains('metrics')));
  });
}

Map<String, Object?> _written(AssayResult result) =>
    jsonObject(jsonDecode(const JsonReporter().report(result)));
