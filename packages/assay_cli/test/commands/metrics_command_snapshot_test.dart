/// `metrics --snapshot <file or directory>`: the record of the metric
/// report of the whole project, written once the reports are, against what
/// the JSON result of the same run says. Each project is a temporary one on
/// disk, each repository a throwaway one outside the project.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// The moment of the runs.
final _now = DateTime.utc(2026, 11, 26, 10);

const _report = 'coverage/lcov.info';

/// A library with a class of two methods, one of them over the limit of
/// strict on parameters, and a function with a loop and a condition.
const _library = '''
/// A cart.
class Cart {
  /// The total.
  int total(List<int> prices) {
    var sum = 0;
    for (final price in prices) {
      if (price > 0) sum += price;
    }
    return sum;
  }

  /// Adds an item.
  void add(int a, int b, int c, int d, int e) {}
}

/// The first price that is free.
int? firstFree(List<int> prices) {
  for (final price in prices) {
    if (price == 0) return price;
  }
  return null;
}
''';

/// A project under the strict preset with [_library] in `lib/cart.dart`
/// and a coverage report that says that two of its lines ran.
Future<String> _project() async {
  final root = await temporaryProject({
    ...publishablePackage,
    'analysis_options.yaml':
        'include: ${developmentVariantAddress('strict')}\n',
    'lib/cart.dart': _library,
    'test/cart_test.dart': 'void main() {}\n',
  });
  writeFile(
    root,
    _report,
    'SF:lib/cart.dart\nDA:5,1\nDA:6,1\nDA:7,0\nend_of_record\n',
  );
  return root;
}

/// The record of the file at [path].
Map<String, Object?> _recordAt(String path) {
  final lines = const LineSplitter().convert(File(path).readAsStringSync());
  return jsonObject(jsonDecode(lines.single));
}

/// The values of [metric] of [unit] in [metrics], the metric report as the
/// JSON reporter writes it.
List<int> _valuesOf(Map<String, Object?> metrics, String metric, String unit) =>
    [
      for (final file in jsonObjects(metrics['files']))
        if (unit == 'file')
          jsonInt(jsonObject(file[metric])['value'])
        else
          for (final declaration in jsonObjects(
            file[unit == 'class' ? 'classes' : 'functions'],
          ))
            if (declaration[metric] case final Map<String, Object?> value)
              jsonInt(value['value']),
    ];

/// The aggregate of each metric of [metrics], the metric report as the JSON
/// reporter writes it, as a record holds them.
Map<String, Object?> _aggregatesOf(Map<String, Object?> metrics) {
  final summaries = {
    for (final summary in jsonObjects(metrics['summaries']))
      summary['metric']: summary,
  };
  return {
    for (final limit in jsonObjects(metrics['limits']))
      jsonText(limit['metric']): {
        'limit': limit['max'],
        'measured': summaries[limit['metric']]?['measured'],
        'sum': _valuesOf(
          metrics,
          jsonText(limit['metric']),
          jsonText(limit['unit']),
        ).fold(0, (sum, value) => sum + value),
        'highest': switch (summaries[limit['metric']]?['highest']) {
          final Map<String, Object?> highest => highest['value'],
          _ => null,
        },
        for (final count in ['overLimit', 'suppressed', 'takenOver'])
          count: summaries[limit['metric']]?[count],
      },
  };
}

void main() {
  group('metrics --snapshot', () {
    test('writes the seven metrics, the code lines, the line coverage and '
        'the duplicated code that the JSON result says, named by the moment '
        'and no-commit outside a repository', () async {
      final root = await _project();

      final run = await runProgram(root, [
        'metrics',
        '--snapshot',
        'snapshots/',
        '--coverage',
        _report,
        '--reporter',
        'json',
      ], setup: RunSetup(now: _now));

      expect(run.exitCode, 0, reason: run.err);
      final metrics = jsonObject(jsonObject(jsonDecode(run.out))['metrics']);
      final record = _recordAt(
        p.join(root, 'snapshots', '20261126T100000Z-no-commit-metrics.json'),
      );
      expect(mismatches(record, readSnapshotSchema()), isEmpty);
      expect(record, containsPair('command', 'metrics'));
      expect(record, containsPair('commit', null));
      expect(record.keys, isNot(contains('gate')));
      expect(record.keys, isNot(contains('violations')));
      expect(record['files'], {'judged': 2, 'notJudged': 0});
      expect(record['metrics'], {
        'codeLines': jsonObjects(
          metrics['files'],
        ).fold(0, (sum, file) => sum + jsonInt(file['codeLines'])),
        'byMetric': _aggregatesOf(metrics),
      });
      expect(
        jsonObject(jsonObject(record['metrics'])['byMetric']).keys,
        hasLength(7),
      );
      expect(record['coverage'], jsonObject(metrics['coverage'])['total']);
      expect(
        record['duplication'],
        jsonObject(metrics['duplication'])['total'],
      );
    });

    test('records the commit in a repository', () async {
      final repository = ThrowawayRepository.at(await _project())..commit();

      final run = await runProgram(repository.root, [
        'metrics',
        '--snapshot',
        'record.json',
      ]);

      expect(run.exitCode, 0, reason: run.err);
      final record = _recordAt(p.join(repository.root, 'record.json'));
      expect(jsonObject(record['commit'])['id'], repository.currentCommit);
      expect(record.keys, isNot(contains('coverage')));
    });

    test('under a configuration error holds the errors and no metric, and '
        'ends with 2', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('strict')}\n'
            'assay:\n  rules:\n    avoid_dynamic:\n      max: 3\n',
        'lib/cart.dart': _library,
      });

      final run = await runProgram(root, [
        'metrics',
        '--snapshot',
        'record.json',
      ]);

      expect(run.exitCode, 2);
      final record = _recordAt(p.join(root, 'record.json'));
      expect(mismatches(record, readSnapshotSchema()), isEmpty);
      expect(jsonObject(record['configuration'])['errors'], 1);
      expect(record.keys, isNot(contains('files')));
      expect(record.keys, isNot(contains('metrics')));
    });

    test('is a usage error with paths: a snapshot records the whole '
        'project', () async {
      final root = await _project();

      final run = await runProgram(root, [
        'metrics',
        'lib',
        '--snapshot',
        'record.json',
      ]);

      expect(run.exitCode, 2);
      expect(run.err, contains('a snapshot records the whole project'));
      expect(File(p.join(root, 'record.json')).existsSync(), isFalse);
    });
  });
}
