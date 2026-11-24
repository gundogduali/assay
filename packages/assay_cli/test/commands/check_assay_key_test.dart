import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/hosts.dart';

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
}
