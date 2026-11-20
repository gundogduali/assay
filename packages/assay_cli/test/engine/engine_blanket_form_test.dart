import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/memory_project.dart';
import '../support/test_rules.dart';

/// What a blanket form, a suppression that names a whole class of
/// diagnostics, does to a rule of assay in assay's engine.
///
/// The engine follows the analyzer host here. There a rule of assay is a
/// lint whatever its tier, so `type=lint` silences it, and `type=warning`
/// and `type=hint` do not, although a blocking rule reports at warning
/// severity. The test of the standard analysis command in the `assay`
/// package states the same for the analyzer host.
void main() {
  final rules = RuleRegistry(const [
    AvoidNonNullAssertion(),
    ReportNamedFunctions(),
  ]);

  Future<AssayResult> judge(
    String source, {
    Set<String> neverSilenced = const {},
  }) async {
    final project = memoryProject({
      'analysis_options.yaml': pluginEntry([
        'avoid_non_null_assertion',
        'report_named_functions',
      ]),
      'lib/source.dart': source,
    });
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

  group('in the engine, the blanket form `type=lint`', () {
    test('silences a rule of assay at one location, blocking or '
        'advisory', () async {
      final result = await judge('''
// The generated half of this pair is not ours to change.
// ignore: type=lint
void target() {}

// The caller has already tested the text for null.
int lengthOf(String? text) => text!.length; // ignore: type=lint

int again(String? text) => text!.length;
''');

      expect(result.violations.map(place), ['avoid_non_null_assertion 8']);
      expect(result.hiddenViolations.map(place), [
        'report_named_functions 3',
        'avoid_non_null_assertion 6',
      ]);
    });

    test('silences every rule of assay in a file it is written for', () async {
      final result = await judge('''
// This file is generated.
// ignore_for_file: type=lint

void target() {}

int lengthOf(String? text) => text!.length;
''');

      expect(result.violations, isEmpty);
      expect(result.hiddenViolations.map(place), [
        'report_named_functions 4',
        'avoid_non_null_assertion 6',
      ]);
    });

    test('silences beside other codes, and in any case and spacing', () async {
      final result = await judge('''
// The generated half of this pair is not ours to change.
// ignore: unused_element, TYPE = Lint
int lengthOf(String? text) => text!.length;
''');

      expect(result.violations, isEmpty);
      expect(result.hiddenViolations, hasLength(1));
    });

    test('does not silence a rule that no suppression silences', () async {
      final result = await judge(
        '''
// This file is generated.
// ignore_for_file: type=lint

// The caller has already tested the text for null.
int lengthOf(String? text) => text!.length; // ignore: type=lint
''',
        neverSilenced: {'avoid_non_null_assertion'},
      );

      expect(result.violations.map(place), ['avoid_non_null_assertion 5']);
      expect(result.hiddenViolations, isEmpty);
    });
  });

  group('in the engine, the blanket forms `type=warning` and `type=hint`', () {
    test('silence no rule of assay, for one location or for a file', () async {
      final result = await judge('''
// This file is generated.
// ignore_for_file: type=warning, type=hint

// The generated half of this pair is not ours to change.
// ignore: type=warning, type=hint
void target() {}

// The caller has already tested the text for null.
int lengthOf(String? text) => text!.length; // ignore: type=warning
''');

      expect(result.violations.map(place), [
        'report_named_functions 6',
        'avoid_non_null_assertion 9',
      ]);
      expect(result.hiddenViolations, isEmpty);
    });
  });
}
