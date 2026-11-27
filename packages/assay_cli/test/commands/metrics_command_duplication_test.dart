/// `metrics` where the check `duplicated_code` is on, as it is under every
/// preset: the metric report with the duplicated code of the files under
/// `lib/`, in the console, JSON and HTML forms. Each project is a
/// temporary one on disk.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/copied_code.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';

/// A copy of the function of [summaryLibrary] in a screen and in a file of
/// `lib/feature/`, beside a file of one line with no copy and a test with
/// a copy of its own.
final Map<String, String> _files = {
  'lib/screens/home.dart': summaryLibrary('homeSummary'),
  'lib/feature/detail.dart': summaryLibrary('detailSummary'),
  'lib/feature/plain.dart': 'int plain() => 1;\n',
  'test/home_test.dart': summaryLibrary('testedSummary'),
};

void main() {
  group('metrics, where duplicated_code is on,', () {
    late String project;

    setUpAll(() async {
      project = await projectWithCopies(_files);
    });

    test('prints the duplicated code of the files under lib/ last, the '
        'files with most duplicated lines first, and exits with 0 however '
        'much is duplicated', () async {
      final run = await _metrics(project, const []);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      expect(boxesIn(run.out).last.title, 'Duplication');
      expect(boxesIn(run.out).last.right, '80.6% * 4 files');
      expect(rowsOfBox(run.out, 'Duplication'), [
        '58 of 72 code lines are duplicated, in 2 regions',
        '1 block of at least 100 tokens and 10 lines, sought across lib/',
        '',
        'Duplicated  Lines  File',
        '-' * 42,
        '     96.7%  29/30  lib/feature/detail.dart',
        '     96.7%  29/30  lib/screens/home.dart',
      ]);
      expect(
        run.out,
        endsWith('+\n5 files measured * 0 values over their limit\n'),
      );
      expect(nonAsciiIn(run.out), isEmpty);
      expect(widestLine(run.out), 100);
    });

    test('writes the same numbers in the JSON report, which matches the '
        'result schema, with the code lines of every file, and in the HTML '
        'report', () async {
      final reports = await Directory.systemTemp.createTemp('assay_metrics_');
      addTearDown(() => reports.delete(recursive: true));
      final page = p.join(reports.path, 'metrics.html');

      final run = await _metrics(project, [
        '--reporter',
        'json',
        '--reporter',
        'html:$page',
      ]);

      expect(run.exitCode, 0);
      final result = jsonObject(jsonDecode(run.out));
      expect(mismatches(result, readResultSchema()), isEmpty);
      final metrics = jsonObject(result['metrics']);
      final duplication = jsonObject(metrics['duplication']);
      expect(duplication['total'], {
        'codeLines': 72,
        'duplicatedLines': 58,
        'percent': 80.6,
      });
      expect(duplication['blocks'], 1);
      expect(_filesOf(duplication), [
        'lib/feature/detail.dart 29/30 1',
        'lib/feature/plain.dart 0/1 0',
        'lib/screens/home.dart 29/30 1',
        'lib/src/order.dart 0/11 0',
      ]);
      expect({
        for (final file in jsonList(metrics['files']))
          jsonObject(file)['path']: jsonObject(file)['codeLines'],
      }, containsPair('test/home_test.dart', 30));
      final html = File(page).readAsStringSync();
      expect(html, contains('<span class="value">80.6%</span>'));
      expect(html, contains('58 of 72 code lines duplicated'));
    });

    test('shows the duplicated code of the files of the given paths alone, '
        'with the copies of their code elsewhere counted', () async {
      final run = await _metrics(project, [
        'lib/feature',
        '--reporter',
        'json',
      ]);

      final metrics = jsonObject(jsonObject(jsonDecode(run.out))['metrics']);
      final duplication = jsonObject(metrics['duplication']);
      expect(run.exitCode, 0);
      expect(_filesOf(duplication), [
        'lib/feature/detail.dart 29/30 1',
        'lib/feature/plain.dart 0/1 0',
      ]);
      expect(duplication['total'], {
        'codeLines': 31,
        'duplicatedLines': 29,
        'percent': 93.6,
      });
    });
  });

  test('metrics shows no duplicated code where duplicated_code is switched '
      'off, and the code lines of every file all the same', () async {
    final project = await projectWithCopies(
      _files,
      options: 'assay:\n  cross_file:\n    duplicated_code: false\n',
    );
    final reports = await Directory.systemTemp.createTemp('assay_metrics_');
    addTearDown(() => reports.delete(recursive: true));
    final page = p.join(reports.path, 'metrics.html');

    final console = await _metrics(project, const []);
    final json = await _metrics(project, [
      '--reporter',
      'json',
      '--reporter',
      'html:$page',
    ]);

    expect(console.exitCode, 0);
    expect(console.out, isNot(contains('Duplication')));
    final result = jsonObject(jsonDecode(json.out));
    expect(mismatches(result, readResultSchema()), isEmpty);
    final metrics = jsonObject(result['metrics']);
    expect(metrics, isNot(contains('duplication')));
    expect(
      [
        for (final file in jsonList(metrics['files']))
          jsonObject(file)['codeLines'],
      ],
      [30, 1, 30, 11, 30],
    );
    expect(File(page).readAsStringSync(), isNot(contains('Duplicat')));
  });
}

/// Each file of [duplication], a `$defs/duplication` of a result, as its
/// path, its duplicated lines over its code lines, and its regions.
List<String> _filesOf(Map<String, Object?> duplication) => [
  for (final file in jsonList(duplication['files']).map(jsonObject))
    '${file['path']} ${file['duplicatedLines']}/${file['codeLines']} '
        '${file['regions']}',
];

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
