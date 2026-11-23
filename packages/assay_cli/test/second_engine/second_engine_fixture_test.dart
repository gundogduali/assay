/// The second engine on a fixture project, with the real standard analysis
/// command and assay's plugin loaded by the analysis server.
///
/// The fixture adopts the core preset through its development variant,
/// switches on two SDK lints and raises one of them to a warning. Its files
/// hold one of each kind of diagnostic: a syntax error, an SDK lint at
/// warning, an SDK lint at info, a warning of the analyzer's own and a
/// violation of a rule of assay.
///
/// These tests are slow: the analysis server compiles assay's plugin on
/// first use.
@Tags(['slow'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/hosts.dart';
import '../support/standard_analysis.dart';

/// The one line of the report that the standard analysis command of the
/// SDK that runs the tests writes for the project at [root], as it is.
Future<String> _reportOfTheCommand(String root) async {
  final run = await Process.run(Platform.resolvedExecutable, [
    'analyze',
    '--format=json',
  ], workingDirectory: root);
  return LineSplitter.split('${run.stdout}').firstWhere(
    (line) => line.startsWith('{'),
    orElse: () => fail('The command gave no report:\n${run.stderr}'),
  );
}

/// What [report], a report of the standard analysis command, holds under
/// [field] for the first diagnostic with the code [code]: a text the SDK
/// words, taken as the command printed it. There has to be one, and it has
/// to say something.
String _printed(String report, String code, String field) {
  final texts = [
    if (jsonDecode(report) case {'diagnostics': final List<Object?> all})
      for (final diagnostic in all)
        if (diagnostic case final Map<String, Object?> one
            when one['code'] == code)
          if (one[field] case final String text) text,
  ];
  expect(texts, isNotEmpty, reason: 'No `$field` of `$code` in the report.');
  expect(texts.first, isNotEmpty);
  return texts.first;
}

void main() {
  group('the second engine, on a fixture project with the real standard '
      'analysis command and the plugin loaded,', () {
    late Project project;
    late AnalysisRun command;
    late AssayResult own;
    late SecondEngineOutcome outcome;
    late SecondEngineResult result;
    late Duration untilStarted;
    late String report;

    setUpAll(() async {
      await resolveFixture(recordedFixture);
      project = Project(fixtureProject(recordedFixture));
      // What the command itself reports, read without the second engine.
      command = await runAnalysisCommand(recordedFixture);
      report = await _reportOfTheCommand(project.root);

      // Both engines side by side: the second engine is started and not
      // waited for, and assay's own engine judges meanwhile.
      final call = Stopwatch()..start();
      final started = SecondEngine(rules: ruleRegistry).judge(project);
      untilStarted = call.elapsed;
      own = await Engine(
        rules: ruleRegistry,
      ).judge(project, project.readConfiguration(ruleRegistry));
      outcome = await started;
      result = switch (outcome) {
        SecondEngineResult() && final result => result,
        SecondEngineFailure() => fail('The second engine failed: $outcome'),
      };
    });

    tearDownAll(() => project.dispose());

    test('returns an SDK lint that the options file raised to a warning as '
        'a blocking violation, an SDK lint at info as an advisory one and '
        "a warning of the analyzer's own as a blocking one, each once", () {
      expect(
        [
          for (final violation in result.violations)
            '${violation.tier.name} ${violation.source.key} '
                '${violation.rule} ${violation.file}:${violation.range}',
        ],
        [
          'advisory sdk prefer_single_quotes lib/advisory.dart:1:18-1:25',
          'blocking sdk unawaited_futures lib/blocking.dart:4:3-4:7',
          'blocking sdk unused_local_variable lib/own_warning.dart:2:9-2:15',
        ],
      );
    });

    test('returns a syntax error as a compile error, once, with what the '
        'command says of it as its message', () {
      expect(
        [
          for (final error in result.compileErrors)
            '${error.code} ${error.file}:${error.range}',
        ],
        ['expected_token lib/broken.dart:2:10-2:11'],
      );
      // The words are the SDK's, and differ from one version of it to the
      // next: here they are only the ones the command printed.
      expect(
        result.compileErrors.single.message,
        _printed(report, 'expected_token', 'problemMessage'),
      );
    });

    test('returns nothing under the name of a rule of assay, although the '
        "command reported the violation of assay's rule that assay's own "
        'engine reports too', () {
      const violation = 'avoid_non_null_assertion lib/of_assay.dart:1:35';
      final names = {for (final rule in ruleRegistry.rules) rule.name};

      expect(command.diagnostics, contains('WARNING $violation'));
      expect([
        for (final violation in own.violations)
          '${violation.rule} ${violation.file}:'
              '${violation.range.startLine}:${violation.range.startColumn}',
      ], contains(violation));
      expect(
        result.violations.where((violation) => names.contains(violation.rule)),
        isEmpty,
      );
      expect(
        result.compileErrors.where((error) => names.contains(error.code)),
        isEmpty,
      );
    });

    test("gives the violation of an SDK lint the command's correction text "
        'as how to fix, and a fingerprint of its rule name, file and '
        'line', () {
      final violation = result.violations.firstWhere(
        (violation) => violation.rule == 'unawaited_futures',
      );

      // The words are the SDK's, and differ from one version of it to the
      // next: how to fix is whatever the command printed as the correction.
      expect(
        violation.howToFix,
        _printed(report, 'unawaited_futures', 'correctionMessage'),
      );
      // Computed outside assay; the line is `  save();`.
      expect(
        violation.fingerprint.published,
        '2c76ded179b4a363bcb73bebcea8d816c43c1e334703ff92def0f012774313fc',
      );
    });

    test("names the compile error as assay's own engine names it: the same "
        'file, range and code. The message of each is the one of its own '
        'analyzer, and the two can word it differently', () {
      String described(CompileError error) =>
          '${error.code} ${error.file}:${error.range}';

      expect(
        result.compileErrors.map(described),
        own.compileErrors.map(described),
      );
      expect(own.compileErrors.single.message, isNotEmpty);
    });

    test('is started without being waited for: the call hands back its '
        'future long before the command has ended', () {
      expect(untilStarted, lessThan(outcome.duration ~/ 4));
    });

    test('returns how long the call took', () {
      expect(outcome.duration, greaterThan(Duration.zero));
    });

    test('reports on the given files only when it is given files', () async {
      final outcome = await SecondEngine(
        rules: ruleRegistry,
      ).judge(project, files: ['lib/advisory.dart', 'lib/clean.dart']);

      expect(
        outcome,
        isA<SecondEngineResult>()
            .having((result) => result.compileErrors, 'compileErrors', isEmpty)
            .having(
              (result) => [
                for (final violation in result.violations)
                  '${violation.rule} ${violation.file}',
              ],
              'violations',
              ['prefer_single_quotes lib/advisory.dart'],
            ),
      );
    });

    test('says that the command could not be run, and returns no result, '
        'when one of the given files does not exist', () async {
      final outcome = await SecondEngine(
        rules: ruleRegistry,
      ).judge(project, files: ['lib/advisory.dart', 'lib/none.dart']);

      expect(
        outcome,
        isA<SecondEngineFailure>().having(
          (failure) => failure.reason,
          'reason',
          allOf(contains('gave no report'), contains('none.dart')),
        ),
      );
    });

    test('says that the command could not be started, and returns no '
        'result, when there is no Dart program to run it with', () async {
      final outcome = await SecondEngine(
        rules: ruleRegistry,
        dartExecutable: project.absolutePath('no_such_dart'),
      ).judge(project);

      expect(
        outcome,
        isA<SecondEngineFailure>().having(
          (failure) => failure.reason,
          'reason',
          contains('could not be started'),
        ),
      );
    });
  });
}
