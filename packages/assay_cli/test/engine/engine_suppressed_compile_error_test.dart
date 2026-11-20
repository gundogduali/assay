import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';

/// A file that does not compile is not judged, whatever a suppression in it
/// says.
///
/// The analyzer applies a suppression to its own diagnostics, compile errors
/// among them, before it hands them out. The engine therefore asks for the
/// compile errors of a file with the suppressions of the file taken out of
/// its text.
void main() {
  final rules = RuleRegistry(const [
    AvoidNonNullAssertion(),
    SuppressionRequiresJustification(),
  ]);

  Future<AssayResult> judge(Map<String, String> files) async {
    final project = memoryProject(
      {'analysis_options.yaml': adoptsPreset, ...files},
      rulesOn: [
        'avoid_non_null_assertion',
        'suppression_requires_justification',
      ],
    );
    try {
      final configuration = project.readConfiguration(rules);
      expect(configuration.errors, isEmpty);
      return await Engine(rules: rules).judge(project, configuration);
    } finally {
      await project.dispose();
    }
  }

  String errorPlace(CompileError error) =>
      '${error.code} ${error.file} ${error.range.startLine}:'
      '${error.range.startColumn}';

  group('the engine, on a file whose compile errors a justified suppression '
      'for the file names,', () {
    late AssayResult result;

    setUpAll(() async {
      result = await judge({
        'lib/broken.dart': '''
// The generator is not run in this checkout.
// ignore_for_file: undefined_identifier, undefined_function, return_of_invalid_type
int total() => missingValue + computeRest();
String name() => 42;

int lengthOf(String? text) => text!.length;
''',
        'lib/fine.dart':
            'int lengthOrZero(String? text) => text?.length ?? 0;\n',
      });
    });

    test('lists the file as not judged, beside the file it judged', () {
      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/broken.dart', FileStatus.notJudged),
        ('lib/fine.dart', FileStatus.judged),
      ]);
    });

    test('reports the compile errors the suppression names, where they are '
        'in the file as it is written', () {
      expect(result.compileErrors.map(errorPlace), [
        'undefined_identifier lib/broken.dart 3:16',
        'undefined_function lib/broken.dart 3:31',
        'return_of_invalid_type lib/broken.dart 4:18',
      ]);
    });

    test('applies no rule to the file and records none of its '
        'suppressions', () {
      expect(result.violations, isEmpty);
      expect(result.hiddenViolations, isEmpty);
      expect(result.suppressions, isEmpty);
    });

    test('fails the project because of the compile errors', () {
      expect(result.verdict, Verdict.fail);
      expect(result.failedBecause, [FailureReason.compileError]);
    });
  });

  group('the engine, on a file whose compile error a suppression for one '
      'location names,', () {
    test('does not judge the file: the suppression on the line above '
        'hides no compile error', () async {
      final result = await judge({
        'lib/broken.dart': '''
int total() {
  // The value arrives with the next change.
  // ignore: undefined_identifier
  return missingValue;
}
''',
      });

      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/broken.dart', FileStatus.notJudged),
      ]);
      expect(result.compileErrors.map(errorPlace), [
        'undefined_identifier lib/broken.dart 4:10',
      ]);
    });

    test('does not judge the file: the suppression that ends the line hides '
        'no compile error, and neither does one without a '
        'justification', () async {
      final result = await judge({
        'lib/broken.dart': '''
int total() {
  return missingValue; // ignore: undefined_identifier
}
''',
      });

      expect(result.filesNotJudged, 1);
      expect(result.compileErrors.map(errorPlace), [
        'undefined_identifier lib/broken.dart 2:10',
      ]);
      expect(result.violations, isEmpty);
    });

    test('does not judge the file: a blanket form hides no compile '
        'error', () async {
      final result = await judge({
        'lib/broken.dart': '''
// The types of this file are checked elsewhere.
// ignore_for_file: type=lint, type=warning, type=hint, invalid_assignment
int count = 'three';
''',
      });

      expect(result.filesNotJudged, 1);
      expect(result.compileErrors.map(errorPlace), [
        'invalid_assignment lib/broken.dart 3:13',
      ]);
    });
  });

  group('the engine, on a file with suppressions that compiles,', () {
    late AssayResult result;

    setUpAll(() async {
      result = await judge({
        'lib/suppressed.dart': '''
// The interface this file mirrors hands out nullable values.
// ignore_for_file: unused_element, undefined_identifier

int justified(String? text) {
  // The caller has already tested the text for null.
  // ignore: assay/avoid_non_null_assertion
  return text!.length;
}

int unjustified(String? text) {
  return text!.length; // ignore: assay/avoid_non_null_assertion
}

int reported(String? text) => text!.length;
''',
      });
    });

    test('judges the file', () {
      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/suppressed.dart', FileStatus.judged),
      ]);
      expect(result.compileErrors, isEmpty);
    });

    test('still applies the suppressions of the file to the rules, and '
        'still judges them as they are written', () {
      String place(ResultViolation violation) =>
          '${violation.rule} ${violation.range.startLine}:'
          '${violation.range.startColumn}';

      expect(result.violations.map(place), [
        'suppression_requires_justification 11:24',
        'avoid_non_null_assertion 14:35',
      ]);
      expect(result.hiddenViolations.map(place), [
        'avoid_non_null_assertion 7:14',
        'avoid_non_null_assertion 11:14',
      ]);
    });

    test('records every suppression of the file as it is written', () {
      expect(
        result.suppressions.map(
          (recorded) => (
            recorded.suppression.line,
            recorded.suppression.codes.join(','),
            recorded.suppression.isJustified,
          ),
        ),
        [
          (2, 'unused_element,undefined_identifier', true),
          (6, 'assay/avoid_non_null_assertion', true),
          (11, 'assay/avoid_non_null_assertion', false),
        ],
      );
    });
  });

  group('the engine, on two files of one library,', () {
    test('does not judge the part whose compile error a suppression names, '
        'and judges the file the part belongs to', () async {
      final result = await judge({
        'lib/whole.dart': '''
part 'half.dart';

int lengthOf(String? text) => text!.length;
''',
        'lib/half.dart': '''
// The value arrives with the next change.
// ignore_for_file: undefined_identifier
part of 'whole.dart';

int total() => missingValue;
''',
      });

      expect(result.files.map((file) => (file.path, file.status)), [
        ('lib/half.dart', FileStatus.notJudged),
        ('lib/whole.dart', FileStatus.judged),
      ]);
      expect(result.compileErrors.map(errorPlace), [
        'undefined_identifier lib/half.dart 5:16',
      ]);
      expect(result.violations.map((violation) => violation.file), [
        'lib/whole.dart',
      ]);
    });
  });
}
