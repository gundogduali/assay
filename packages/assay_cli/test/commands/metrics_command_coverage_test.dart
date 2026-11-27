/// `metrics --coverage <file>`: the metric report with the line coverage of
/// the files under `lib/` by a coverage report the project's tests wrote.
/// Each project is a temporary one on disk, with a report written by the
/// test and the modification times set by it.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

/// A file of five coverable lines: 1, 2, 3, 5 and 6.
const _five =
    'int f(int x) {\n'
    '  print(x);\n'
    '  return x + 1;\n'
    '}\n'
    'int g() {\n'
    '  return f(1);\n'
    '}\n';

/// A project under the strict preset with three files under `lib/`, two of
/// them in `lib/feature/`, and a test.
final Map<String, String> _files = {
  ...publishablePackage,
  'analysis_options.yaml': 'include: ${developmentVariantAddress('strict')}\n',
  'lib/listed.dart': _five,
  'lib/feature/half.dart': _five,
  'lib/feature/unlisted.dart': _five,
  'test/listed_test.dart': 'void main() {}\n',
};

/// The report the tests wrote: four of the five lines of `lib/listed.dart`
/// ran and two of `lib/feature/half.dart`; `lib/feature/unlisted.dart` no
/// test loaded; and a record of the test, which is not measured.
const _report =
    'SF:lib/listed.dart\n'
    'DA:1,1\nDA:2,1\nDA:3,0\nDA:5,2\nDA:6,2\n'
    'end_of_record\n'
    'SF:lib/feature/half.dart\n'
    'DA:1,1\nDA:2,1\nDA:3,0\nDA:5,0\nDA:6,0\n'
    'end_of_record\n'
    'SF:test/listed_test.dart\n'
    'DA:1,1\n'
    'end_of_record\n';

void main() {
  group('metrics --coverage', () {
    late String project;

    setUpAll(() async {
      project = await temporaryProject(_files);
      _writeReport(project, 'coverage/lcov.info', _report);
    });

    test('adds the line coverage of the files under lib/ to the console '
        'report, the lowest share first, and exits with 0 however low it '
        'is', () async {
      final run = await _metrics(project, ['--coverage', 'coverage/lcov.info']);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      final boxes = boxesIn(run.out);
      expect(boxes.map((box) => box.title).skip(boxes.length - 2), [
        'Line coverage',
        'Duplication',
      ]);
      expect(boxes[boxes.length - 2].right, '40.0% * 3 files');
      expect(rowsOfBox(run.out, 'Line coverage'), [
        '6 of 15 coverable lines ran, by the report coverage/lcov.info',
        '1 file not in the report, counted as not run',
        'Listed in the report and not measured: 1 file of the project',
        '',
        'Coverage  Lines  File',
        '-' * 61,
        '    0.0%    0/5  lib/feature/unlisted.dart  not in the report',
        '   40.0%    2/5  lib/feature/half.dart',
        '   80.0%    4/5  lib/listed.dart',
      ]);
      expect(boxes.last.right, '0.0% * 3 files');
      expect(rowsOfBox(run.out, 'Duplication'), [
        '0 of 21 code lines are duplicated, in 0 regions',
        '0 blocks of at least 100 tokens and 10 lines, sought across lib/',
      ]);
      expect(
        run.out,
        endsWith('+\n4 files measured * 0 values over their limit\n'),
      );
    });

    test('writes the same numbers in the JSON report, which matches the '
        'result schema, and in the HTML report', () async {
      final reports = await Directory.systemTemp.createTemp('assay_metrics_');
      addTearDown(() => reports.delete(recursive: true));
      final page = p.join(reports.path, 'metrics.html');

      final run = await _metrics(project, [
        '--coverage',
        'coverage/lcov.info',
        '--reporter',
        'json',
        '--reporter',
        'html:$page',
      ]);

      expect(run.exitCode, 0);
      final result = jsonObject(jsonDecode(run.out));
      expect(mismatches(result, readResultSchema()), isEmpty);
      final coverage = jsonObject(jsonObject(result['metrics'])['coverage']);
      expect(coverage['total'], {
        'coverableLines': 15,
        'coveredLines': 6,
        'percent': 40.0,
      });
      expect(
        [
          for (final file in jsonList(coverage['files']))
            jsonObject(file)['path'],
        ],
        [
          'lib/feature/half.dart',
          'lib/feature/unlisted.dart',
          'lib/listed.dart',
        ],
      );
      expect(coverage['notInReport'], 1);
      expect(coverage['leftOut'], 1);
      expect(coverage['outsideProject'], 0);
      final html = File(page).readAsStringSync();
      expect(html, contains('<span class="value">40.0%</span>'));
      expect(html, contains('6 of 15 lines ran'));
    });

    test(
      'measures the coverage of the files of the given paths alone',
      () async {
        final run = await _metrics(project, [
          'lib/feature',
          '--coverage',
          'coverage/lcov.info',
          '--reporter',
          'json',
        ]);

        final metrics = jsonObject(jsonObject(jsonDecode(run.out))['metrics']);
        final coverage = jsonObject(metrics['coverage']);
        expect(run.exitCode, 0);
        expect(jsonList(coverage['files']), hasLength(2));
        expect(coverage['total'], {
          'coverableLines': 10,
          'coveredLines': 2,
          'percent': 20.0,
        });
      },
    );

    test('reads no coverage report that it is not given, though one lies in '
        'coverage/', () async {
      final run = await _metrics(project, ['--reporter', 'json']);

      final metrics = jsonObject(jsonObject(jsonDecode(run.out))['metrics']);
      expect(run.exitCode, 0);
      expect(metrics, isNot(contains('coverage')));
    });

    test('refuses a report it cannot read, one that is not lcov, and one '
        'that names no file of the project that is there, also by paths '
        'relative to another base directory, as a usage error that writes '
        'no result', () async {
      _writeReport(project, 'coverage/broken.info', 'SF:lib/listed.dart\n');
      _writeReport(
        project,
        'coverage/elsewhere.info',
        'SF:/home/ci/app/lib/listed.dart\nDA:1,1\nend_of_record\n',
      );
      // As `format_coverage --lcov -b lib` writes it.
      _writeReport(
        project,
        'coverage/from_lib.info',
        'SF:listed.dart\nDA:1,1\nend_of_record\n',
      );
      final refused = {
        'coverage/missing.info':
            'assay could not read the coverage report at '
            '`coverage/missing.info`: ',
        'coverage/broken.info':
            'The file `coverage/broken.info` is no coverage report in the '
            'lcov format: ',
        'coverage/elsewhere.info':
            'The coverage report `coverage/elsewhere.info` names no file of '
            'the project: its first record is of '
            '`/home/ci/app/lib/listed.dart`.',
        'coverage/from_lib.info':
            'The coverage report `coverage/from_lib.info` names no file of '
            'the project: its first record is of `listed.dart`.',
      };

      for (final MapEntry(key: report, value: message) in refused.entries) {
        final run = await _metrics(project, ['--coverage', report]);

        expect(run.exitCode, 2, reason: report);
        expect(run.err, startsWith(message), reason: report);
        expect(run.err, contains('Usage: assay metrics'), reason: report);
        expect(run.out, isEmpty, reason: report);
      }
    });

    test('is described in the help of the command', () async {
      final run = await _metrics(project, ['--help']);

      expect(run.out, contains('--coverage=<lcov file>'));
      expect(run.out, contains('assay runs no test'));
    });
  });
}

/// When the files of a project were last modified, and when the report was
/// written after them.
final _written = DateTime(2026, 11, 25, 10);
final _reported = DateTime(2026, 11, 25, 11);

/// Writes the report [text] at [path] in the project at [root], and sets
/// every source file of the project to [_written] and the report to
/// [_reported], so that no file is newer than the report.
void _writeReport(String root, String path, String text) {
  writeFile(root, path, text);
  for (final file in Directory(p.join(root, 'lib')).listSync(recursive: true)) {
    if (file is File) file.setLastModifiedSync(_written);
  }
  File(p.join(root, path)).setLastModifiedSync(_reported);
}

typedef _Run = ({int exitCode, String out, String err});

/// Runs `metrics` with [arguments] in the project at [root].
Future<_Run> _metrics(String root, List<String> arguments) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay([
    'metrics',
    ...arguments,
  ], CommandEnvironment(workingDirectory: root, out: out, err: err));
  return (exitCode: exitCode, out: '$out', err: '$err');
}
