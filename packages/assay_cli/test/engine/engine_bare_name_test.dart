import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';
import '../support/test_rules.dart';

/// What the name of a rule of assay alone, without the prefix `assay/`,
/// does in a suppression in assay's engine: what the prefixed form does.
///
/// A suppression names an SDK lint by its name alone, and so it may name a
/// rule of assay. The analysis server applies only the prefixed form to a
/// plugin's diagnostic; the plugin adapter applies the name alone itself, so
/// the two hosts agree. The test of the standard analysis command in the
/// `assay` package states the same for the analyzer host.
void main() {
  final rules = RuleRegistry(const [
    AvoidNonNullAssertion(),
    ReportNamedFunctions(),
  ]);

  Future<AssayResult> judge(
    String source, {
    Set<String> neverSilenced = const {},
  }) async {
    final project = memoryProject(
      {'analysis_options.yaml': adoptsPreset, 'lib/source.dart': source},
      rulesOn: ['avoid_non_null_assertion', 'report_named_functions'],
    );
    try {
      final configuration = project.readConfiguration(rules);
      expect(configuration.errors, isEmpty);
      return await Engine(
        rules: rules,
        neverSilenced: neverSilenced,
      ).judge(project, configuration);
    } finally {
      await project.dispose();
    }
  }

  String place(ResultViolation violation) =>
      '${violation.rule} ${violation.range.startLine}';

  group('in the engine, the name of a rule of assay alone', () {
    test('silences the rule at one location as the prefixed form does: the '
        'line below a comment of its own, the line of a comment that ends '
        'code', () async {
      final result = await judge('''
// The generated half of this pair is not ours to change.
// ignore: report_named_functions
void target() {}

// The caller has already tested the text for null.
int lengthOf(String? text) => text!.length; // ignore: avoid_non_null_assertion

// The caller has already tested the text for null.
// ignore: assay/avoid_non_null_assertion
int prefixed(String? text) => text!.length;
''');

      expect(result.violations, isEmpty);
      expect(result.hiddenViolations.map(place), [
        'report_named_functions 3',
        'avoid_non_null_assertion 6',
        'avoid_non_null_assertion 10',
      ]);
    });

    test('silences no other line', () async {
      final result = await judge('''
// The caller has already tested the text for null.
// ignore: avoid_non_null_assertion
int lengthOf(String? text) => text!.length;
int again(String? text) => text!.length;
''');

      expect(result.violations.map(place), ['avoid_non_null_assertion 4']);
      expect(result.hiddenViolations.map(place), [
        'avoid_non_null_assertion 3',
      ]);
    });

    test('silences every violation of the rule in a file it is written for, '
        'and no other rule', () async {
      final result = await judge('''
// This file is generated.
// ignore_for_file: avoid_non_null_assertion

void target() {}

int lengthOf(String? text) => text!.length;

int again(String? text) => text!.length;
''');

      expect(result.violations.map(place), ['report_named_functions 4']);
      expect(result.hiddenViolations.map(place), [
        'avoid_non_null_assertion 6',
        'avoid_non_null_assertion 8',
      ]);
    });

    test('silences among other codes, and in any case', () async {
      final result = await judge('''
// The generated half of this pair is not ours to change.
// ignore: unused_element, Report_Named_Functions, AVOID_NON_NULL_ASSERTION
int target(String? text) => text!.length;
''');

      expect(result.violations, isEmpty);
      expect(result.hiddenViolations.map(place), [
        'report_named_functions 3',
        'avoid_non_null_assertion 3',
      ]);
    });

    test('does not silence a rule that no suppression silences, for one '
        'location or for a file', () async {
      final result = await judge(
        '''
// This file is generated.
// ignore_for_file: avoid_non_null_assertion

// The caller has already tested the text for null.
int lengthOf(String? text) => text!.length; // ignore: avoid_non_null_assertion
''',
        neverSilenced: {'avoid_non_null_assertion'},
      );

      expect(result.violations.map(place), ['avoid_non_null_assertion 5']);
      expect(result.hiddenViolations, isEmpty);
    });

    test('is recorded as a suppression with the code as written, in lower '
        'case', () async {
      final result = await judge('''
// The caller has already tested the text for null.
// ignore: Avoid_Non_Null_Assertion
int lengthOf(String? text) => text!.length;
''');

      expect(
        result.suppressions.map((recorded) => recorded.suppression.codes),
        [
          ['avoid_non_null_assertion'],
        ],
      );
    });
  });
}
