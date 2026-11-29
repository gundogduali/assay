import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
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

    test('names the rule that is switched off in the head of the console '
        'report', () async {
      final out = StringBuffer();

      await runAssay(
        ['check'],
        CommandEnvironment(
          workingDirectory: fixtureProject('switched_off_project'),
          out: out,
          err: StringBuffer(),
        ),
      );

      expect(rowsOfBox('$out', 'assay check'), [
        'Preset        core (development variant)',
        'Rules         10',
        'Files         3',
        'Switched off  avoid_dynamic',
      ]);
      expect(rowsOfBox('$out', 'x FAIL'), [
        '1 blocking * 0 advisory * 1 of 3 files',
        '-> Next: fix the blocking violations, then run `assay check` again.',
      ]);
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

    test('reports no configuration error for the conditions on duplication '
        'and the keys of duplicated_code, and judges as it judges without '
        'them', () async {
      final without = await checkProjectAt(await projectSaying(''));
      final written = await checkProjectAt(
        await projectSaying(
          '  cross_file:\n'
          '    duplicated_code:\n'
          '      min_tokens: 150\n'
          '      min_lines: 12\n'
          '  gate:\n'
          '    duplication:\n'
          '      max_on_new_lines: 3\n'
          '      max_overall: 4.5\n'
          '      small_change: 30\n',
        ),
      );

      expect(written.exitCode, 0);
      expect(written.exitCode, without.exitCode);
      expect(written.violations, without.violations);
      expect(jsonObject(written.result['config'])['errors'], isEmpty);
    });

    test('reports no configuration error for fail_on_advisory, and judges '
        'as it judges without it: it is a setting of the gate, and exits '
        'with 2 on one that is not true or false', () async {
      final without = await checkProjectAt(await projectSaying(''));
      final written = await checkProjectAt(
        await projectSaying(
          '  gate:\n'
          '    fail_on_advisory: true\n',
        ),
      );
      final wrong = await checkProjectAt(
        await projectSaying(
          '  gate:\n'
          '    fail_on_advisory: always\n',
        ),
      );

      expect(written.exitCode, 0);
      expect(written.exitCode, without.exitCode);
      expect(written.violations, without.violations);
      expect(jsonObject(written.result['config'])['errors'], isEmpty);
      expect(wrong.exitCode, 2);
      expect(jsonObject(wrong.result['config'])['errors'], [
        {
          'file': 'analysis_options.yaml',
          'key': 'assay.gate.fail_on_advisory',
          'message': 'The value has the wrong type: expected true or false.',
        },
      ]);
    });

    test('exits with 2 on a key that duplicated_code does not have, and '
        'names its four keys, and on a min_tokens under 20', () async {
      final run = await checkProjectAt(
        await projectSaying(
          '  cross_file:\n'
          '    duplicated_code:\n'
          '      max_tokens: 50\n'
          '      min_tokens: 10\n',
        ),
      );

      expect(run.exitCode, 2);
      expect(jsonObject(run.result['config'])['errors'], [
        {
          'file': 'analysis_options.yaml',
          'key': 'assay.cross_file.duplicated_code.max_tokens',
          'message':
              'The cross-file check `duplicated_code` has no key '
              '`max_tokens`. Its keys are `enabled`, `exclude`, `min_tokens` '
              'and `min_lines`.',
        },
        {
          'file': 'analysis_options.yaml',
          'key': 'assay.cross_file.duplicated_code.min_tokens',
          'message':
              'The value has the wrong type: expected a whole number, 20 or '
              'more.',
        },
      ]);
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
