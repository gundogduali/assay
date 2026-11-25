import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/hosts.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

/// `check` on the fixture projects that adopt the core preset and tune it
/// under the `assay:` key. `both_hosts/assay_key_test.dart` runs the
/// standard analysis command on the same projects.
void main() {
  group('check, on a fixture project that switches avoid_dynamic off under '
      'the assay: key,', () {
    test('reports no violation of the rule, and still judges with the other '
        'rules of the preset', () async {
      final run = await checkFixture('switched_off_project');

      expect(run.violations, [
        'avoid_non_null_assertion lib/switched_off.dart:3:35',
      ]);
      expect(run.exitCode, 1);
    });

    test('names the rule that is switched off in its result', () async {
      final run = await checkFixture('switched_off_project');

      expect(run.result['config'], {
        'optionsFile': 'analysis_options.yaml',
        'preset': 'core',
        'packagesNotFetched': false,
        'rulesOff': ['avoid_dynamic'],
        'errors': <Object?>[],
      });
    });

    test('names the rule that is switched off below the first line of the '
        'console report', () async {
      final out = StringBuffer();

      await runAssay(
        ['check'],
        CommandEnvironment(
          workingDirectory: fixtureProject('switched_off_project'),
          out: out,
          err: StringBuffer(),
        ),
      );

      expect(
        '$out',
        startsWith(
          'assay check * core (development variant) * 10 rules * 3 files\n'
          '  Rules switched off: avoid_dynamic\n'
          '\n',
        ),
      );
      expect(
        '$out',
        endsWith(
          '\n'
          'x FAIL  1 blocking * 0 advisory * 1 of 3 files\n'
          '  Next: fix the blocking violations, then run `assay check` '
          'again.\n',
        ),
      );
    });
  });

  group('check, on a fixture project that tunes avoid_dynamic under the '
      'assay: key,', () {
    test('judges with a rule parameter that an included options file sets: '
        'with allow_json_maps set to false, a map from strings to dynamic '
        'values is a violation', () async {
      final run = await checkFixture('tuned_project');

      expect(run.violations, contains('avoid_dynamic lib/json.dart:1:13'));
    });

    test("is silent for the rule in a path of the rule's own exclude, and "
        'for that rule only', () async {
      final run = await checkFixture('tuned_project');

      expect(run.violations, [
        'avoid_non_null_assertion lib/interop/ffi.dart:3:35',
        'avoid_dynamic lib/json.dart:1:13',
      ]);
      expect(run.result['config'], containsPair('rulesOff', isEmpty));
    });
  });

  group('check, on a project that sets gate conditions under the assay: '
      'key,', () {
    /// A project of one file that adopts the core preset, whose options
    /// file says [assay] under the `assay:` key, which holds nothing where
    /// [assay] is empty.
    Future<String> projectSaying(String assay) => temporaryProject({
      ...publishablePackage,
      'lib/numbers.dart': 'int twice(int value) => value * 2;\n',
      'analysis_options.yaml':
          'include: package:assay_lints/core.yaml\n'
          'assay:\n'
          '$assay',
    });

    test('reports no configuration error, and judges as it judges without '
        'them: they are conditions of the gate on a coverage report, and '
        'no rule', () async {
      final without = await checkProjectAt(await projectSaying(''));
      final conditions = await checkProjectAt(
        await projectSaying(
          '  gate:\n'
          '    coverage:\n'
          '      min_on_new_lines: 80\n'
          '      min_overall: 72.5\n'
          '      small_change: 10\n',
        ),
      );

      expect(conditions.exitCode, 0);
      expect(conditions.exitCode, without.exitCode);
      expect(conditions.violations, without.violations);
      expect(jsonObject(conditions.result['config'])['errors'], isEmpty);
    });

    test('exits with 2 on a key that the conditions on coverage do not '
        'have, and names the keys they have', () async {
      final run = await checkProjectAt(
        await projectSaying(
          '  gate:\n'
          '    coverage:\n'
          '      threshold: 80\n',
        ),
      );

      expect(run.exitCode, 2);
      expect(jsonObject(run.result['config'])['errors'], [
        {
          'file': 'analysis_options.yaml',
          'key': 'assay.gate.coverage.threshold',
          'message':
              'The `assay.gate.coverage` key has no key `threshold`. Its '
              'keys are `min_on_new_lines`, `min_overall` and '
              '`small_change`.',
        },
      ]);
    });
  });
}
