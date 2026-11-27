import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/reporters/console_metric_items.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/markup.dart';
import '../support/temporary_project.dart';

void main() {
  group('metrics, on a fixture project with values over their limits,', () {
    late _Run run;

    setUpAll(() async {
      run = await _metrics('metrics_project');
    });

    test('exits with 0, for a metric over its limit belongs to check', () {
      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
    });

    test('draws the files not measured, the summary and the values the '
        'highest first, each in a box, in a form that fits a terminal', () {
      expect(titlesIn(run.out).take(3), [
        'assay metrics',
        'Not measured',
        'Metrics',
      ]);
      expect(rowsOfBox(run.out, 'assay metrics'), [
        'Preset  strict (development variant)',
        'Files   3',
      ]);
      expect(
        rowsOfBox(run.out, 'Not measured')[2],
        'lib/broken.dart  not measured * 1 compile error',
      );
      expect(rowsOfBox(run.out, 'Metrics'), [
        'Metric                 Limit  Measured  Highest  Over limit',
        '-' * 75,
        'cyclomatic complexity     10        16       11           1',
        'cognitive complexity      15        16       16           1',
        'function length           40        16       46           1',
        'nesting depth              3        16        4           2  '
            '(1 taken over)',
        'parameter count            4        16        5           2  '
            '(1 suppressed)',
        'methods per class       none         2        2           -',
        'file length               30         3      113           2  '
            '(1 suppressed)',
      ]);
      expect(rowsOfBox(run.out, 'Function length').take(6), [
        'No limit in test/**, integration_test/**, test_driver/**',
        '',
        '   Value  File                  Line   Name',
        '   ${'-' * 63}',
        '      46  test/long_test.dart   1:6    main          no limit here',
        '!     45  lib/over_limits.dart  53:14  longList',
      ]);
      expect(
        run.out,
        endsWith(
          '\n3 files measured * 1 not measured * 9 values over their '
          'limit\n',
        ),
      );
      expect(nonAsciiIn(run.out), isEmpty);
      expect(widestLine(run.out), 100);
    });
  });

  group('metrics', () {
    test('writes the result schema with the command metrics and the metrics '
        'field with --reporter json, which check does not write', () async {
      final measured = await _metrics(
        'metrics_project',
        arguments: ['--reporter', 'json'],
      );
      final judged = await _run([
        'check',
        '--reporter',
        'json',
      ], workingDirectory: fixtureProject('metrics_project'));

      final result = jsonObject(jsonDecode(measured.out));
      expect(measured.exitCode, 0);
      expect(result['command'], 'metrics');
      expect(jsonObject(result['metrics'])['files'], hasLength(3));
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(jsonObject(jsonDecode(judged.out)), isNot(contains('metrics')));
    });

    test('writes the JSON report to a file that the reporter names', () async {
      final reports = await Directory.systemTemp.createTemp('assay_metrics_');
      addTearDown(() => reports.delete(recursive: true));
      final file = p.join(reports.path, 'metrics.json');

      final run = await _metrics(
        'metrics_project',
        arguments: ['--reporter', 'json:$file'],
      );

      expect(run.exitCode, 0);
      expect(run.out, isEmpty);
      final written = jsonObject(jsonDecode(File(file).readAsStringSync()));
      expect(written['command'], 'metrics');
    });

    test('writes the HTML report to a file that the reporter names: one '
        'page of the package with every value and the marks', () async {
      final reports = await Directory.systemTemp.createTemp('assay_metrics_');
      addTearDown(() => reports.delete(recursive: true));
      final file = p.join(reports.path, 'report', 'metrics.html');

      final run = await _metrics(
        'metrics_project',
        arguments: ['--reporter', 'html:$file', '--reporter', 'console'],
      );

      expect(run.exitCode, 0);
      expect(titlesIn(run.out).first, 'assay metrics');
      final page = File(file).readAsStringSync();
      expect(page, startsWith('<!DOCTYPE html>'));
      expect(page, contains('<title>assay metric report: metrics_project'));
      expect(page, contains('longList'));
      expect(page, contains('class="n over"'));
      expect(page, contains('class="n quiet"'));
      expect(page, contains('id="not-measured"'));
    });

    test('gives every function its cognitive complexity, the same in the '
        'JSON, HTML and console forms', () async {
      final reports = await Directory.systemTemp.createTemp('assay_metrics_');
      addTearDown(() => reports.delete(recursive: true));
      final json = p.join(reports.path, 'metrics.json');
      final html = p.join(reports.path, 'metrics.html');

      final run = await _metrics(
        'metrics_project',
        arguments: [
          ...['--reporter', 'json:$json', '--reporter', 'html:$html'],
          ...['--reporter', 'console'],
        ],
      );

      final inJson = _cognitiveInJson(File(json).readAsStringSync());
      expect(run.exitCode, 0);
      expect(inJson, hasLength(16));
      expect(inJson['lib/over_limits.dart nestedCount'], 16);
      expect(inJson['lib/over_limits.dart deeplyNested'], 10);
      expect(inJson['lib/over_limits.dart nameOf'], 1);
      expect(inJson['lib/measured.dart Cart.total'], 3);
      expect(inJson['lib/measured.dart pick in largest'], 1);
      expect(_cognitiveInHtml(File(html).readAsStringSync()), inJson);
      final inConsole = _cognitiveInConsole(run.out);
      expect(inConsole, hasLength(MetricItems.shownAtLeast));
      for (final MapEntry(:key, :value) in inConsole.entries) {
        expect(inJson[key], value, reason: key);
      }
    });

    test('marks the nesting depth of a function over the cognitive '
        'complexity limit as taken over by max_cognitive_complexity, the '
        'same in the JSON, HTML and console forms, and its cognitive '
        'complexity as over its limit', () async {
      final reports = await Directory.systemTemp.createTemp('assay_metrics_');
      addTearDown(() => reports.delete(recursive: true));
      final json = p.join(reports.path, 'metrics.json');
      final html = p.join(reports.path, 'metrics.html');

      final run = await _metrics(
        'metrics_project',
        arguments: [
          ...['--reporter', 'json:$json', '--reporter', 'html:$html'],
          ...['--reporter', 'console'],
        ],
      );

      final result = jsonObject(jsonDecode(File(json).readAsStringSync()));
      final nested = _functionIn(result, 'lib/over_limits.dart', 'nestedCount');
      expect(run.exitCode, 0);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(jsonObject(nested['nestingDepth']), {
        'value': 4,
        'limit': 3,
        'overLimit': true,
        'suppressed': false,
        'takenOverBy': 'max_cognitive_complexity',
      });
      expect(
        jsonObject(nested['cognitiveComplexity']),
        allOf(containsPair('overLimit', true), isNot(contains('takenOverBy'))),
      );
      expect(
        [
          for (final summary in jsonObjects(
            jsonObject(result['metrics'])['summaries'],
          ))
            if (jsonInt(summary['takenOver']) > 0)
              '${summary['metric']} ${summary['takenOver']}',
        ],
        ['nestingDepth 1'],
      );
      expect(
        run.out,
        contains(
          '| !      4  lib/over_limits.dart  99:5   nestedCount    taken over ',
        ),
      );
      expect(
        textsOf(rowsOf(File(html).readAsStringSync(), 'functions')).values,
        contains(
          equals([
            'nestedCount',
            '6',
            '▲16 / 15',
            '15',
            '△4 / 3taken over',
            '1',
            'lib/over_limits.dart:99',
          ]),
        ),
      );
    });

    test('is the one command that writes the HTML report: check and gate '
        'refuse it as a usage error', () async {
      for (final command in ['check', 'gate']) {
        final run = await _run([
          command,
          '--reporter',
          'html:report.html',
        ], workingDirectory: fixtureProject('metrics_project'));

        expect(run.exitCode, 2, reason: command);
        expect(
          run.err,
          contains(
            '`$command` does not write with the reporter `html`. Its '
            'reporters are: console, json, sarif, gitlab, github, markdown. '
            'The reporter `html` writes the metric report only: `assay '
            'metrics --reporter html:<file>`.',
          ),
        );
        expect(run.out, isEmpty);
      }
    });

    test('exits with 3 when a report file cannot be written, and shows its '
        'last line on standard error in the place of a verdict', () async {
      final run = await _metrics(
        'metrics_project',
        arguments: ['--reporter', 'json:lib'],
      );

      expect(run.exitCode, 3);
      expect(run.err, contains('assay could not write the report to `lib`'));
      expect(
        run.err,
        endsWith(
          '3 files measured * 1 not measured * 9 values over their '
          'limit\n',
        ),
      );
    });

    test('measures only the given paths, and says so', () async {
      final run = await _metrics(
        'metrics_project',
        arguments: ['lib/measured.dart'],
      );

      expect(run.exitCode, 0);
      expect(rowsOfBox(run.out, 'assay metrics'), [
        'Preset  strict (development variant)',
        'Files   1 in the given paths',
      ]);
    });

    test('refuses a reporter that does not write the metric report, as a '
        'usage error', () async {
      final run = await _metrics(
        'metrics_project',
        arguments: ['--reporter', 'sarif'],
      );

      expect(run.exitCode, 2);
      expect(
        run.err,
        startsWith(
          '`metrics` does not write with the reporter `sarif`. Its reporters '
          'are: console, json, html.',
        ),
      );
      expect(run.out, isEmpty);
    });

    test('refuses a path outside the project, as a usage error', () async {
      final run = await _metrics('metrics_project', arguments: ['../other']);

      expect(run.exitCode, 2);
      expect(
        run.err,
        startsWith('The path `../other` is outside the project.'),
      );
    });

    test(
      'exits with 2 and measures nothing on a configuration error',
      () async {
        final project = await temporaryProject({
          'analysis_options.yaml':
              'include: ${developmentVariantAddress('strict')}\n'
              '\n'
              'assay:\n'
              '  rules:\n'
              '    max_parameters:\n'
              '      max: many\n',
          'lib/a.dart': 'int f() => 1;\n',
        });

        final run = await _run(['metrics'], workingDirectory: project);

        expect(run.exitCode, 2);
        expect(boxesIn(run.out)[1].title, 'x Configuration errors');
        expect(boxesIn(run.out)[1].right, '1');
        expect(
          run.out,
          endsWith('+\nx 1 configuration error, nothing was measured\n'),
        );
      },
    );

    test('is listed among the commands of the program', () async {
      final run = await _run([
        '--help',
      ], workingDirectory: fixtureProject('metrics_project'));

      expect(
        run.out,
        contains(
          '  metrics         Prints the metric report of the project, or of the '
          'given paths.',
        ),
      );
    });
  });
}

typedef _Run = ({int exitCode, String out, String err});

/// The cognitive complexity of each function of the JSON report [text], by
/// its file and its name.
Map<String, int> _cognitiveInJson(String text) => {
  for (final file in jsonObjects(
    jsonObject(jsonObject(jsonDecode(text))['metrics'])['files'],
  ))
    for (final function in jsonObjects(file['functions']))
      '${file['path']} ${function['name']}': jsonInt(
        jsonObject(function['cognitiveComplexity'])['value'],
      ),
};

/// The cognitive complexity of each function of the HTML report [page], by
/// its file and its name, as the data of the page holds it.
Map<String, int> _cognitiveInHtml(String page) {
  final data = dataOf(page);
  final paths = jsonList(data['paths']);
  final functions = jsonObject(data['functions']);
  final column = jsonList(functions['columns']).indexOf('cognitiveComplexity');
  return {
    for (final row in jsonList(functions['rows']).map(jsonList))
      '${paths[jsonInt(row[0])]} ${row[1]}': jsonInt(row[column]),
  };
}

/// The cognitive complexity of each function that the console report [text]
/// lists in the box of the metric, by its file and its name.
Map<String, int> _cognitiveInConsole(String text) => {
  for (final row in rowsOfBox(text, 'Cognitive complexity'))
    if (RegExp(r'^[ !] +(\d+)  (\S+) +\d+:\d+ +(.+)$').firstMatch(row)
        case final match?)
      '${match[2]} ${match[3]}': int.parse(match[1] ?? ''),
};

/// The function named [name] in the file at [path] of the JSON report
/// [result].
Map<String, Object?> _functionIn(
  Map<String, Object?> result,
  String path,
  String name,
) => jsonObjects(
  jsonObjects(
    jsonObject(result['metrics'])['files'],
  ).singleWhere((file) => file['path'] == path)['functions'],
).singleWhere((function) => function['name'] == name);

/// Runs `metrics` with [arguments] in the fixture project named [fixture].
Future<_Run> _metrics(String fixture, {List<String> arguments = const []}) =>
    _run(['metrics', ...arguments], workingDirectory: fixtureProject(fixture));

/// Runs the command-line program with [arguments] in [workingDirectory].
Future<_Run> _run(
  List<String> arguments, {
  required String workingDirectory,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(workingDirectory: workingDirectory, out: out, err: err),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
