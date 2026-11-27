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

void main() {
  group('check, on a fixture project with violations,', () {
    late _Run run;

    setUpAll(() async {
      run = await _check('violating_project');
    });

    test('exits with 1', () {
      expect(run.exitCode, 1);
    });

    // The fixture adopts the core preset, so every blocking rule judges it:
    // its two suppressions without a justification are violations beside
    // the three uses of the '!' operator that no suppression hides.
    test('prints the violations under their files, each violated rule once '
        'with its real message and how-to-fix text, and the verdict, to '
        'standard output', () {
      expect(run.out, '''
+- assay check ------------------------------------------------------------------------------------+
| Preset  core (development variant)                                                               |
| Rules   11                                                                                       |
| Files   5                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- Violations ---------------------------------------------------------------------- 5 in 2 files -+
|    Line   Rule                                Tier                                               |
|    ---------------------------------------------------                                           |
| lib/suppressed.dart  4 violations                                                                |
| x  8:24   suppression_requires_justification  blocking                                           |
| x  14:14  avoid_non_null_assertion            blocking                                           |
| x  18:3   suppression_requires_justification  blocking                                           |
| x  20:14  avoid_non_null_assertion            blocking                                           |
|                                                                                                  |
| lib/violating.dart  1 violation                                                                  |
| x  2:14   avoid_non_null_assertion            blocking                                           |
+--------------------------------------------------------------------------------------------------+

+- Rules ------------------------------------------------------------------------------------------+
| Rule                                Tier      Count                                              |
| ---------------------------------------------------                                              |
| suppression_requires_justification  blocking      2                                              |
|   This suppression has no justification: the line directly above it is not a plain comment that  |
|   says why it is needed.                                                                         |
|   -> Fix what the suppression hides and delete it, or write the reason in a '//' comment on the  |
|      line directly above the suppression (above the code line, when the suppression ends one);   |
|      each suppression needs its own.                                                             |
|                                                                                                  |
| avoid_non_null_assertion            blocking      3                                              |
|   The '!' operator throws at run time when the value is null.                                    |
|   -> Handle the null case: test for null, or use '??', '?.' or a null-check pattern.             |
+--------------------------------------------------------------------------------------------------+

+- x FAIL -----------------------------------------------------------------------------------------+
| 5 blocking * 0 advisory * 2 of 5 files                                                           |
| -> Next: fix the blocking violations, then run `assay check` again.                              |
+--------------------------------------------------------------------------------------------------+
''');
      expect(run.err, isEmpty);
    });

    test('draws every line of a box 100 columns wide, the width of a page '
        'that is no terminal', () {
      expect([
        for (final line in run.out.split('\n'))
          if (line.isNotEmpty) line.length,
      ], everyElement(100));
    });

    test('draws its boxes as wide as the terminal that standard output is, '
        'kept between 60 and 120 columns, and a report to a file 100 '
        'columns wide all the same', () async {
      final reports = await Directory.systemTemp.createTemp('assay_widths_');
      addTearDown(() => reports.delete(recursive: true));
      final file = p.join(reports.path, 'report.txt');
      Future<String> topOf(int columns) async {
        final out = StringBuffer();
        await runAssay(
          ['check', '--reporter', 'console', '--reporter', 'console:$file'],
          CommandEnvironment(
            workingDirectory: fixtureProject('violating_project'),
            out: out,
            err: StringBuffer(),
            outIsTerminal: true,
            terminalColumns: columns,
          ),
        );
        return '$out'.split('\n').first;
      }

      expect(ConsoleStyle.columnsOf(await topOf(72)), 72);
      expect(ConsoleStyle.columnsOf(await topOf(30)), 60);
      expect(ConsoleStyle.columnsOf(await topOf(240)), 120);
      expect(File(file).readAsStringSync(), run.out);
    });
  });

  group('check', () {
    test('exits with 0 on a clean project', () async {
      final run = await _check('clean_project');

      expect(run.exitCode, 0);
      expect(run.out, '''
+- assay check ------------------------------------------------------------------------------------+
| Preset  core (development variant)                                                               |
| Rules   11                                                                                       |
| Files   1                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- ok PASS ----------------------------------------------------------------------------------------+
| 0 blocking * 0 advisory * 0 of 1 file                                                            |
+--------------------------------------------------------------------------------------------------+
''');
      expect(run.err, isEmpty);
    });

    test('exits with 1 on a file that does not compile, and reports it as '
        'not judged', () async {
      final run = await _check('broken_project');

      expect(run.exitCode, 1);
      expect(titlesIn(run.out), ['assay check', 'Not judged', 'x FAIL']);
      expect(rowsOfBox(run.out, 'Not judged').skip(2), [
        'lib/broken.dart  not judged * 1 compile error',
        'x  2:22  invalid_assignment',
        "         A value of type 'String' can't be assigned to a variable of "
            "type 'int'.",
      ]);
      expect(run.out, isNot(contains('avoid_non_null_assertion')));
      expect(rowsOfBox(run.out, 'x FAIL'), [
        '0 blocking * 0 advisory * 0 of 1 file * 1 not judged',
        '-> Next: fix the compile errors, then run `assay check` again.',
      ]);
    });

    test('exits with 1 on a file whose compile errors a justified '
        'suppression names, and reports it as not judged', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
        'lib/broken.dart': '''
// The generator is not run in this checkout.
// ignore_for_file: undefined_identifier, undefined_function, return_of_invalid_type
int total() => missingValue + computeRest();
String name() => 42;
''',
      });

      final run = await _run(['check'], workingDirectory: project);

      expect(run.exitCode, 1);
      final rows = rowsOfBox(run.out, 'Not judged');
      expect(rows.sublist(2, 4), [
        'lib/broken.dart  not judged * 3 compile errors',
        'x  3:16  undefined_identifier',
      ]);
      expect(rows, contains('x  3:31  undefined_function'));
      expect(rows, contains('x  4:18  return_of_invalid_type'));
      expect(rowsOfBox(run.out, 'x FAIL'), [
        '0 blocking * 0 advisory * 0 of 0 files * 1 not judged',
        '-> Next: fix the compile errors, then run `assay check` again.',
      ]);
    });

    test('exits with 2 on a configuration error, judges nothing and prints '
        'the file and the key of each error in its report', () async {
      final run = await _check('misconfigured_project');

      expect(run.exitCode, 2);
      expect(run.out, '''
+- assay check ------------------------------------------------------------------------------------+
| Preset  core (development variant)                                                               |
| Rules   11                                                                                       |
| Files   0                                                                                        |
+--------------------------------------------------------------------------------------------------+

+- x Configuration errors --------------------------------------------------------------------- 2 -+
| analysis_options.yaml: assay.excluded                                                            |
|   The `assay:` key has no key `excluded`. Its keys are `exclude`, `rules`, `cross_file`,         |
|   `assets`, `project_files` and `gate`.                                                          |
|                                                                                                  |
| analysis_options.yaml: assay.rules.avoid_non_null_assertion.max                                  |
|   The rule `avoid_non_null_assertion` has no rule parameter named `max`.                         |
+--------------------------------------------------------------------------------------------------+

+- x FAIL -----------------------------------------------------------------------------------------+
| 2 configuration errors * nothing was judged                                                      |
| -> Next: correct the configuration errors, then run `assay check` again.                         |
+--------------------------------------------------------------------------------------------------+
''');
      expect(run.err, isEmpty);
    });

    test('exits with 2 and judges nothing when an included file that is '
        "not a preset replaces the preset's rule map", () async {
      final project = await temporaryProject({
        'analysis_options.yaml':
            'include: [package:assay_lints/core.yaml, local.yaml]\n',
        'local.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''',
        'lib/violating.dart': 'dynamic value = 1;\n',
      });

      final run = await _run(['check'], workingDirectory: project);

      expect(run.exitCode, 2);
      expect(
        rowsOfBox(run.out, 'x Configuration errors').first,
        'local.yaml: plugins.assay',
      );
      expect(rowsOfBox(run.out, 'x FAIL'), _nothingJudged);
    });

    test('exits with 2 and judges nothing when a hand-written file that is '
        "named like a preset replaces the preset's rule map", () async {
      for (final preset in [
        'package:assay_lints/core.yaml',
        developmentVariantAddress('core'),
      ]) {
        final project = await temporaryProject({
          'analysis_options.yaml': 'include: [$preset, config/core.yaml]\n',
          'config/core.yaml': '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
''',
          'lib/violating.dart': 'dynamic value = 1;\n',
        });

        final run = await _run(['check'], workingDirectory: project);

        expect(run.exitCode, 2, reason: preset);
        expect(
          rowsOfBox(run.out, 'x Configuration errors').first,
          'config/core.yaml: plugins.assay',
          reason: preset,
        );
        expect(rowsOfBox(run.out, 'x FAIL'), _nothingJudged, reason: preset);
      }
    });

    test('exits with 2 and judges nothing when a file that is not a preset '
        'carries the plugins.assay entry and no preset is adopted', () async {
      const entry = '''
plugins:
  assay:
    version: 0.1.0
    diagnostics:
      avoid_dynamic: false
      avoid_non_null_assertion: true
''';
      final ownFile = await temporaryProject({
        'analysis_options.yaml': entry,
        'lib/violating.dart': 'dynamic value = 1;\n',
      });
      final includedFile = await temporaryProject({
        'analysis_options.yaml': 'include: local.yaml\n',
        'local.yaml': entry,
        'lib/violating.dart': 'dynamic value = 1;\n',
      });

      final own = await _run(['check'], workingDirectory: ownFile);
      final included = await _run(['check'], workingDirectory: includedFile);

      expect(own.exitCode, 2);
      expect(
        rowsOfBox(own.out, 'x Configuration errors').first,
        'analysis_options.yaml: plugins.assay',
      );
      expect(rowsOfBox(own.out, 'assay check').first, 'Preset  none');
      expect(included.exitCode, 2);
      expect(
        rowsOfBox(included.out, 'x Configuration errors').first,
        'local.yaml: plugins.assay',
      );
      for (final run in [own, included]) {
        expect(
          unbroken(unframed(run.out)),
          contains('`include: package:assay_lints/core.yaml`'),
        );
        expect(unbroken(unframed(run.out)), contains('`assay:` key'));
        expect(rowsOfBox(run.out, 'x FAIL'), _nothingJudged);
      }
    });

    test('exits with 2 in a directory that adopts no preset, and points to '
        '`init`', () async {
      final empty = await Directory.systemTemp.createTemp('assay_check_');
      addTearDown(() => empty.delete(recursive: true));

      final run = await _run(['check'], workingDirectory: empty.path);

      expect(run.exitCode, 2);
      expect(titlesIn(run.out), [
        'assay check',
        'x Configuration errors',
        'x FAIL',
      ]);
      expect(
        rowsOfBox(run.out, 'x Configuration errors').first,
        startsWith('analysis_options.yaml'),
      );
      expect(
        unbroken(unframed(run.out)),
        contains('Run `assay init` to adopt a preset.'),
      );
      expect(run.err, isEmpty);
    });

    test('judges only the paths it is given, and names that scope', () async {
      final run = await _check(
        'violating_project',
        arguments: ['lib/clean.dart', 'lib/interop'],
      );

      expect(run.exitCode, 0);
      expect(run.out, '''
+- assay check ------------------------------------------------------------------------------------+
| Preset  core (development variant)                                                               |
| Rules   11                                                                                       |
| Files   2 in the given paths                                                                     |
+--------------------------------------------------------------------------------------------------+

+- ok PASS ----------------------------------------------------------------------------------------+
| 0 blocking * 0 advisory * 0 of 2 files                                                           |
+--------------------------------------------------------------------------------------------------+
''');
    });

    test('judges a file in a directory whose name starts with a dot when '
        'it is given the path of the file', () async {
      final run = await _check(
        'dot_directory_project',
        arguments: ['lib/.impl/hidden.dart'],
      );

      expect(run.exitCode, 1);
      expect(rowsOfBox(run.out, 'Violations').skip(2), [
        'lib/.impl/hidden.dart  2 violations',
        'x  2:9   avoid_dynamic             blocking',
        'x  3:14  avoid_non_null_assertion  blocking',
      ]);
      expect(rowsOfBox(run.out, 'x FAIL'), [
        '2 blocking * 0 advisory * 1 of 1 file',
        '-> Next: fix the blocking violations, then run `assay check` again.',
      ]);
    });

    test('judges nothing, and passes, when it is given a path in a '
        'directory directly under the project root whose name starts with '
        'a dot', () async {
      for (final path in ['.history', '.history/lib/main_20261120.dart']) {
        final run = await _check('dot_directory_project', arguments: [path]);

        expect(run.exitCode, 0, reason: path);
        expect(titlesIn(run.out), ['assay check', 'ok PASS'], reason: path);
        expect(
          rowsOfBox(run.out, 'assay check').last,
          'Files   0 in the given paths',
          reason: path,
        );
        expect(rowsOfBox(run.out, 'ok PASS'), [
          '0 blocking * 0 advisory * 0 of 0 files',
        ], reason: path);
      }
    });

    test('exits with 2 on a path that does not exist', () async {
      final run = await _check(
        'violating_project',
        arguments: ['lib/missing.dart'],
      );

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('lib/missing.dart'));
    });

    test('exits with 2 on a path outside the project', () async {
      final run = await _check('violating_project', arguments: ['..']);

      expect(run.exitCode, 2);
      expect(run.err, contains('outside the project'));
    });

    test('exits with 3 when it cannot write a report file, names the path '
        'and the cause, and still shows the verdict', () async {
      // The path is one of a directory, which no file can be written at.
      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json:lib'],
      );

      expect(run.exitCode, 3);
      expect(run.out, isEmpty);
      final [failure, verdict] = run.err.trimRight().split('\n');
      expect(
        failure,
        allOf(
          startsWith('assay could not write the report to `lib`: '),
          hasLength(greaterThan(46)),
        ),
      );
      expect(verdict, 'x FAIL  5 blocking * 0 advisory * 2 of 5 files');
    });
  });

  group('the --reporter option', () {
    late Directory reports;

    setUp(() async {
      reports = await Directory.systemTemp.createTemp('assay_reports_');
    });

    tearDown(() => reports.delete(recursive: true));

    test('writes the console report to a file when it names one', () async {
      final file = p.join(reports.path, 'report.txt');

      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'console:$file'],
      );

      expect(run.exitCode, 1);
      expect(run.out, isEmpty);
      expect(
        File(file).readAsStringSync(),
        (await _check('violating_project')).out,
      );
    });

    test('is repeatable: every report is written', () async {
      final first = p.join(reports.path, 'first.txt');
      final second = p.join(reports.path, 'second.txt');

      final run = await _check(
        'clean_project',
        arguments: [
          '--reporter=console',
          '--reporter=console:$first',
          '--reporter=console:$second',
        ],
      );

      expect(run.exitCode, 0);
      expect(rowsOfBox(run.out, 'ok PASS'), [
        '0 blocking * 0 advisory * 0 of 1 file',
      ]);
      expect(File(first).readAsStringSync(), run.out);
      expect(File(second).readAsStringSync(), run.out);
    });

    test('exits with 2 when two reports are to go to the same file, '
        'however each names it, and writes neither', () async {
      final file = p.join(reports.path, 'report.json');
      final otherwise = p.join(reports.path, 'sub', '..', 'report.json');

      final run = await _check(
        'clean_project',
        arguments: ['--reporter', 'json:$file', '--reporter', 'sarif:$file'],
      );
      final namedOtherwise = await _check(
        'clean_project',
        arguments: [
          '--reporter=json:$file',
          '--reporter=console',
          '--reporter=sarif:$otherwise',
        ],
      );

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        run.err,
        startsWith(
          'The reporters `json` and `sarif` are both given the file '
          '`$file`, and the second report would take the place of the '
          'first. Name a file of its own for each.\n',
        ),
      );
      expect(namedOtherwise.exitCode, 2);
      expect(namedOtherwise.out, isEmpty);
      expect(File(file).existsSync(), isFalse);
    });

    test('exits with 2 when two reports that are each one document are '
        'to go to standard output, which would hold two and be none, and '
        'writes neither', () async {
      final file = p.join(reports.path, 'report.json');

      final run = await _check(
        'clean_project',
        arguments: ['--reporter', 'json', '--reporter', 'sarif'],
      );
      final theSameTwice = await _check(
        'clean_project',
        arguments: ['--reporter=gitlab', '--reporter=gitlab'],
      );
      final besideOthers = await _check(
        'clean_project',
        arguments: [
          '--reporter=console',
          '--reporter=sarif',
          '--reporter=json:$file',
          '--reporter=gitlab',
        ],
      );

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        run.err,
        startsWith(
          'The reporters `json` and `sarif` both write to standard output, '
          'each a document of its own, and what reads standard output '
          'could read neither. Name a file for one of them, such as '
          '`sarif:<file>`.\n',
        ),
      );
      expect(theSameTwice.exitCode, 2);
      expect(theSameTwice.out, isEmpty);
      expect(besideOthers.exitCode, 2);
      expect(besideOthers.out, isEmpty);
      expect(
        besideOthers.err,
        startsWith('The reporters `sarif` and `gitlab` both write to '),
      );
      expect(File(file).existsSync(), isFalse);
    });

    test('writes one document to standard output beside any number in '
        'files, and beside the reports that are lines, in the order they '
        'are asked for: the console report, and the GitHub reporter, whose '
        'lines a workflow reads out of a log', () async {
      final file = p.join(reports.path, 'report.sarif');

      final documents = await _check(
        'violating_project',
        arguments: [
          '--reporter=json',
          '--reporter=sarif:$file',
          '--reporter=gitlab:${p.join(reports.path, 'gitlab.json')}',
        ],
      );
      final lines = await _check(
        'violating_project',
        arguments: ['--reporter=github', '--reporter=console'],
      );
      final besideADocument = await _check(
        'violating_project',
        arguments: ['--reporter=console', '--reporter=json'],
      );

      expect(documents.exitCode, 1);
      expect(jsonDecode(documents.out), isA<Map<String, Object?>>());
      expect(jsonDecode(File(file).readAsStringSync()), isNotNull);
      expect(lines.exitCode, 1);
      expect(lines.out, startsWith('::error '));
      expect(lines.out, contains('\n+- assay check -'));
      expect(besideADocument.exitCode, 1);
      expect(
        besideADocument.out,
        '${(await _check('violating_project')).out}${documents.out}',
      );
    });

    test('knows of every reporter whether its report is one document: one '
        'that writes a JSON value is one, and so is the Markdown report, '
        'which starts with its heading, and each is refused beside '
        'another on standard output', () async {
      for (final name in judgementReporters) {
        final report = (await _check(
          'clean_project',
          arguments: ['--reporter=$name'],
        )).out;
        Object? decoded;
        try {
          decoded = jsonDecode(report);
        } on FormatException {
          decoded = report.startsWith('## assay check: ') ? report : null;
        }

        expect(
          ReportTarget.parse(name).isOneDocument,
          decoded != null,
          reason: name,
        );
      }
    });

    test('exits with 2 on a reporter that does not exist', () async {
      final run = await _check(
        'clean_project',
        arguments: ['--reporter', 'teletype'],
      );

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('teletype'));
    });

    test('writes the console report in the form for a terminal when '
        'standard output is one, and in the plain form to a file all the '
        'same', () async {
      final file = p.join(reports.path, 'report.txt');

      final piped = await _check('violating_project');
      final onTerminal = await _check(
        'violating_project',
        arguments: ['--reporter', 'console', '--reporter', 'console:$file'],
        outIsTerminal: true,
      );

      expect(piped.out, isNot(contains('\x1B')));
      expect(nonAsciiIn(piped.out), isEmpty);
      expect(onTerminal.out, contains(_failOnTerminal));
      expect(File(file).readAsStringSync(), piped.out);
    });
  });

  group('the --color option', () {
    test('is auto unless given: the plain form when standard output is not '
        'a terminal, and the form for a terminal when it is one', () async {
      final piped = await _check('violating_project');
      final asked = await _check(
        'violating_project',
        arguments: ['--color=auto'],
      );
      final onTerminal = await _check(
        'violating_project',
        arguments: ['--color', 'auto'],
        outIsTerminal: true,
      );

      expect(asked.out, piped.out);
      expect(rowsOfBox(piped.out, 'x FAIL').first, startsWith('5 blocking * '));
      expect(onTerminal.out, contains(_failOnTerminal));
      expect(
        rowsOfBox(onTerminal.out, '✗ FAIL').first,
        startsWith('5 blocking · '),
      );
    });

    test('with always, forces the form for a terminal, colour and Unicode '
        'marks, where standard output is not one', () async {
      final piped = await _check(
        'violating_project',
        arguments: ['--color=always'],
      );
      final onTerminal = await _check('violating_project', outIsTerminal: true);

      expect(piped.exitCode, 1);
      expect(piped.out, onTerminal.out);
      expect(piped.out, contains('\x1B['));
      expect(withoutColour(piped.out), startsWith('╭─ assay check ─'));
      expect(rowsOfBox(piped.out, 'Violations').sublist(2, 4), [
        'lib/suppressed.dart  4 violations',
        '✗  8:24   suppression_requires_justification  blocking',
      ]);
    });

    test('with never, forces the plain form on a terminal', () async {
      final piped = await _check('violating_project');
      final onTerminal = await _check(
        'violating_project',
        arguments: ['--color=never'],
        outIsTerminal: true,
      );

      expect(onTerminal.exitCode, 1);
      expect(onTerminal.out, piped.out);
    });

    test('with auto, keeps the Unicode marks and writes no colour on a '
        'terminal when NO_COLOR is set', () async {
      final coloured = await _check('violating_project', outIsTerminal: true);
      final run = await _check(
        'violating_project',
        outIsTerminal: true,
        noColour: true,
      );

      expect(run.out, isNot(contains('\x1B')));
      expect(run.out, withoutColour(coloured.out));
      expect(
        rowsOfBox(run.out, '✗ FAIL').first,
        startsWith('5 blocking · 0 advisory · '),
      );
    });

    test('with always, colours although NO_COLOR is set: the option is the '
        'narrower wish', () async {
      final run = await _check(
        'clean_project',
        arguments: ['--color=always'],
        noColour: true,
      );

      const terminal = ConsoleStyle.terminal;
      expect(run.out, contains(terminal.bold(terminal.green('✓ PASS'))));
    });

    test('changes nothing in a report that goes to a file, and nothing in '
        'the JSON report', () async {
      final reports = await Directory.systemTemp.createTemp('assay_reports_');
      addTearDown(() => reports.delete(recursive: true));
      final file = p.join(reports.path, 'report.txt');

      final plain = await _check('violating_project');
      final json = await _check(
        'violating_project',
        arguments: ['--reporter', 'json'],
      );
      final forced = await _check(
        'violating_project',
        arguments: [
          '--color=always',
          '--reporter',
          'json',
          '--reporter',
          'console:$file',
        ],
      );

      expect(forced.out, json.out);
      expect(File(file).readAsStringSync(), plain.out);
    });

    test('exits with 2 on a value it does not have', () async {
      final run = await _check('clean_project', arguments: ['--color=loud']);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, contains('loud'));
    });
  });

  group('check, where the packages of the project are not fetched,', () {
    test('fails on the configuration error and says to fetch them, as the '
        'gate says', () async {
      final root = await temporaryProject({
        'pubspec.yaml': 'name: temporary_project\n',
        'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
        'lib/a.dart': 'int a() => 1;\n',
      });
      File(p.join(root, '.dart_tool', 'package_config.json')).deleteSync();

      final run = await _run(['check'], workingDirectory: root);

      expect(run.exitCode, 2);
      expect(
        unbroken(unframed(run.out)),
        contains(
          'Next: fetch the packages of the project with `flutter pub get` or '
          '`dart pub get` (the package `assay_lints`, which holds the '
          'presets, cannot be resolved), then run `assay check` again.',
        ),
      );
    });
  });

  group('check, asked for the JSON reporter on a fixture project with '
      'violations,', () {
    late _Run run;
    late Map<String, Object?> result;

    setUpAll(() async {
      run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json'],
      );
      result = jsonDecode(run.out) as Map<String, Object?>;
    });

    test('exits with 1 and writes nothing but the result to standard '
        'output', () {
      expect(run.exitCode, 1);
      expect(run.err, isEmpty);
    });

    test('writes a result that matches the description of schema version '
        '3', () {
      expect(result['schema'], 'assay.result/3');
      expect(mismatches(result, readResultSchema()), isEmpty);
    });

    test('writes the tool, the command, the scope, the verdict and the '
        'configuration', () {
      expect(result['tool'], {'name': 'assay', 'version': assayVersion});
      expect(result['command'], 'check');
      expect(result['scope'], 'project');
      expect(result['verdict'], 'fail');
      expect(result['failedBecause'], ['blocking_violation']);
      expect(result['config'], {
        'optionsFile': 'analysis_options.yaml',
        'preset': 'core',
        'packagesNotFetched': false,
        'rulesOff': <Object?>[],
        'errors': <Object?>[],
      });
    });

    test('writes the counts and the files with their status', () {
      expect(result['summary'], {
        'filesJudged': 5,
        'filesNotJudged': 0,
        'blocking': 5,
        'advisory': 0,
        'newSuppressions': 0,
        'newCoverageIgnores': 0,
        'inBaseline': 0,
        'crossFile': 0,
        'projectFile': 0,
      });
      expect(result['files'], [
        for (final path in [
          'lib/clean.dart',
          'lib/interop/ffi.dart',
          'lib/suppressed.dart',
          'lib/suppressed_for_file.dart',
          'lib/violating.dart',
        ])
          {
            'path': path,
            'changed': false,
            'status': 'judged',
            'notJudgedBecause': <String>[],
          },
      ]);
      expect(result['compileErrors'], isEmpty);
    });

    test('writes every violation with its fingerprint', () {
      Map<String, Object?> nonNullAssertion(
        String file,
        int line,
        String fingerprint,
      ) => {
        'rule': 'avoid_non_null_assertion',
        'source': 'assay',
        'tier': 'blocking',
        'file': file,
        'range': {
          'startLine': line,
          'startColumn': 14,
          'endLine': line,
          'endColumn': 15,
        },
        'message':
            "The '!' operator throws at run time when the value is null.",
        'howToFix':
            "Handle the null case: test for null, or use '??', '?.' or a "
            'null-check pattern.',
        'fingerprint': fingerprint,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      };
      Map<String, Object?> unjustifiedSuppression(
        int line,
        int startColumn,
        int endColumn,
        String fingerprint,
      ) => {
        'rule': 'suppression_requires_justification',
        'source': 'assay',
        'tier': 'blocking',
        'file': 'lib/suppressed.dart',
        'range': {
          'startLine': line,
          'startColumn': startColumn,
          'endLine': line,
          'endColumn': endColumn,
        },
        'message':
            'This suppression has no justification: the line directly above '
            'it is not a plain comment that says why it is needed.',
        'howToFix':
            'Fix what the suppression hides and delete it, or write the '
            "reason in a '//' comment on the line directly above the "
            'suppression (above the code line, when the suppression ends '
            'one); each suppression needs its own.',
        'fingerprint': fingerprint,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      };

      // The fingerprints were computed outside assay, from the rule, the
      // file, the text of the line and the ordinal: the line
      // `return text!.length;` for the '!' operator, and for a suppression
      // the line its comment is on. `lib/suppressed.dart` has that line a
      // first time on line 4, where a suppression hides the violation; the
      // hidden violation is counted, so the two below are the second and
      // the third.
      expect(result['violations'], [
        unjustifiedSuppression(
          8,
          24,
          65,
          'a6cebd42dec632ed4533f32b66433f1d1e44140ebe63cbcd92c11c0e6d4b205b',
        ),
        nonNullAssertion(
          'lib/suppressed.dart',
          14,
          '73b9a786e4c3888914c0951999ace46189108c93abb9618cba6313c9b6f4b753',
        ),
        unjustifiedSuppression(
          18,
          3,
          44,
          '8a7f5d7a3763362a69163fc284613ee14f2ed2365f5a4c71d7256b597284ece9',
        ),
        nonNullAssertion(
          'lib/suppressed.dart',
          20,
          '93124960792189e365701cb56cbe47c89e349863f68fd8a9429fb5a5fcaff46c',
        ),
        nonNullAssertion(
          'lib/violating.dart',
          2,
          'c2213049c32c7582e1d6c4db6b0abb2873f57c7b050b5dba52c6a8954faae04b',
        ),
      ]);
    });

    test('writes every suppression', () {
      expect(result['suppressions'], [
        for (final (line, code, justified) in [
          (3, 'assay/avoid_non_null_assertion', true),
          (8, 'assay/avoid_non_null_assertion', false),
          (13, 'other_plugin/avoid_non_null_assertion', true),
          (18, 'assay/avoid_non_null_assertion', false),
        ])
          {
            'file': 'lib/suppressed.dart',
            'line': line,
            'scope': 'line',
            'codes': [code],
            'justified': justified,
            'new': false,
          },
        {
          'file': 'lib/suppressed_for_file.dart',
          'line': 2,
          'scope': 'file',
          'codes': ['assay/avoid_non_null_assertion'],
          'justified': true,
          'new': false,
        },
      ]);
      expect(result['configurationChanges'], isEmpty);
    });
  });

  group('check, asked for the JSON reporter,', () {
    late Directory reports;

    setUp(() async {
      reports = await Directory.systemTemp.createTemp('assay_reports_');
    });

    tearDown(() => reports.delete(recursive: true));

    test('writes a passing result for a clean project', () async {
      final run = await _check(
        'clean_project',
        arguments: ['--reporter', 'json'],
      );
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(run.exitCode, 0);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['verdict'], 'pass');
      expect(result['failedBecause'], isEmpty);
      expect(result['violations'], isEmpty);
    });

    test('writes the compile errors of a file that is not judged', () async {
      final run = await _check(
        'broken_project',
        arguments: ['--reporter', 'json'],
      );
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(run.exitCode, 1);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['failedBecause'], ['compile_error']);
      expect(result['files'], [
        {
          'path': 'lib/broken.dart',
          'changed': false,
          'status': 'not_judged',
          'notJudgedBecause': ['compile_error'],
        },
        {
          'path': 'lib/fine.dart',
          'changed': false,
          'status': 'judged',
          'notJudgedBecause': <String>[],
        },
      ]);
      expect(result['compileErrors'], [
        {
          'file': 'lib/broken.dart',
          'range': {
            'startLine': 2,
            'startColumn': 22,
            'endLine': 2,
            'endColumn': 36,
          },
          'code': 'invalid_assignment',
          'message': contains("can't be assigned"),
        },
      ]);
    });

    test('exits with 2 on a configuration error, and writes a result that '
        'fails because of it and names each error', () async {
      final run = await _check(
        'misconfigured_project',
        arguments: ['--reporter', 'json'],
      );
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(run.exitCode, 2);
      expect(run.err, isEmpty);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['verdict'], 'fail');
      expect(result['failedBecause'], ['configuration_error']);
      expect(result['files'], isEmpty);
      expect(result['violations'], isEmpty);
      expect(jsonObject(result['config'])['errors'], [
        {
          'file': 'analysis_options.yaml',
          'key': 'assay.excluded',
          'message':
              'The `assay:` key has no key `excluded`. Its keys are '
              '`exclude`, `rules`, `cross_file`, `assets`, `project_files` '
              'and `gate`.',
        },
        {
          'file': 'analysis_options.yaml',
          'key': 'assay.rules.avoid_non_null_assertion.max',
          'message':
              'The rule `avoid_non_null_assertion` has no rule parameter '
              'named `max`.',
        },
      ]);
    });

    test('names the scope of the paths it is given', () async {
      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json', 'lib/violating.dart'],
      );
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(run.exitCode, 1);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['scope'], 'paths');
      expect(result['files'], hasLength(1));
    });

    test('writes the result to a file when the option names one', () async {
      final file = p.join(reports.path, 'result.json');

      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json:$file'],
      );

      expect(run.exitCode, 1);
      expect(run.out, isEmpty);
      expect(
        File(file).readAsStringSync(),
        (await _check(
          'violating_project',
          arguments: ['--reporter', 'json'],
        )).out,
      );
    });

    test('creates the directory of a report file where it does not exist, '
        'every missing one above it too, and exits with the code of the '
        'verdict', () async {
      final file = p.join(reports.path, 'nodir', 'deeper', 'result.json');

      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'json:$file'],
      );

      expect(run.exitCode, 1);
      expect(run.out, isEmpty);
      expect(run.err, isEmpty);
      expect(
        File(file).readAsStringSync(),
        (await _check(
          'violating_project',
          arguments: ['--reporter', 'json'],
        )).out,
      );
    });

    test('creates the directory of a report file that is named relative '
        'to the project root', () async {
      final project = await temporaryProject({
        'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
        'lib/clean.dart': 'int one() => 1;\n',
      });

      final run = await _run([
        'check',
        '--reporter',
        'json:nodir/out.json',
      ], workingDirectory: project);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      final result =
          jsonDecode(
                File(p.join(project, 'nodir', 'out.json')).readAsStringSync(),
              )
              as Map<String, Object?>;
      expect(result['verdict'], 'pass');
    });

    test('still writes the other reports when one report file cannot be '
        'written, and exits with 3', () async {
      final file = p.join(reports.path, 'result.json');
      final after = p.join(reports.path, 'after.json');
      // A file stands where the directory of this report would have to be.
      final blocked = p.join(file, 'report.txt');

      final run = await _check(
        'violating_project',
        arguments: [
          '--reporter',
          'console',
          '--reporter',
          'json:$file',
          '--reporter',
          'console:$blocked',
          '--reporter',
          'json:$after',
        ],
      );

      expect(run.exitCode, 3);
      expect(run.out, (await _check('violating_project')).out);
      expect(
        run.err,
        startsWith('assay could not write the report to `$blocked`: '),
      );
      expect(
        run.err,
        endsWith('\nx FAIL  5 blocking * 0 advisory * 2 of 5 files\n'),
      );
      for (final written in [file, after]) {
        final result =
            jsonDecode(File(written).readAsStringSync())
                as Map<String, Object?>;
        expect(result['verdict'], 'fail', reason: written);
      }
    });

    test('runs beside the console reporter in one call', () async {
      final file = p.join(reports.path, 'result.json');

      final run = await _check(
        'violating_project',
        arguments: ['--reporter', 'console', '--reporter', 'json:$file'],
      );
      final result =
          jsonDecode(File(file).readAsStringSync()) as Map<String, Object?>;

      expect(run.exitCode, 1);
      expect(run.out, (await _check('violating_project')).out);
      expect(mismatches(result, readResultSchema()), isEmpty);
      expect(result['violations'], hasLength(5));
    });
  });

  group('the command-line program', () {
    test('exits with 2 on a command it does not have', () async {
      final run = await _run([
        'inspect',
      ], workingDirectory: fixtureProject('clean_project'));

      expect(run.exitCode, 2);
      expect(run.err, contains('inspect'));
    });

    test('exits with 2 on an option a command does not have', () async {
      final run = await _check('clean_project', arguments: ['--loud']);

      expect(run.exitCode, 2);
      expect(run.err, contains('loud'));
    });

    test('prints its commands and exits with 0 when asked for help', () async {
      final run = await _run([
        '--help',
      ], workingDirectory: fixtureProject('clean_project'));

      expect(run.exitCode, 0);
      expect(run.out, contains('Usage: assay <command> [arguments]'));
      expect(run.out, contains('check'));
      expect(run.err, isEmpty);
    });
  });
}

/// How the plain console report of a judgement ends whose configuration has
/// one error.
/// The rows of the verdict of a judgement under one configuration error.
const _nothingJudged = [
  '1 configuration error * nothing was judged',
  '-> Next: correct the configuration errors, then run `assay check` again.',
];

/// The title of a verdict that fails, in the form for a terminal.
final String _failOnTerminal = ConsoleStyle.terminal.bold(
  ConsoleStyle.terminal.red('✗ FAIL'),
);

typedef _Run = ({int exitCode, String out, String err});

/// Runs `check` with [arguments] in the fixture project named [fixture].
Future<_Run> _check(
  String fixture, {
  List<String> arguments = const [],
  bool outIsTerminal = false,
  bool noColour = false,
}) => _run(
  ['check', ...arguments],
  workingDirectory: fixtureProject(fixture),
  outIsTerminal: outIsTerminal,
  noColour: noColour,
);

/// Runs the command-line program with [arguments] in [workingDirectory].
Future<_Run> _run(
  List<String> arguments, {
  required String workingDirectory,
  bool outIsTerminal = false,
  bool noColour = false,
}) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(
      workingDirectory: workingDirectory,
      out: out,
      err: err,
      outIsTerminal: outIsTerminal,
      noColour: noColour,
    ),
  );
  return (exitCode: exitCode, out: '$out', err: '$err');
}
