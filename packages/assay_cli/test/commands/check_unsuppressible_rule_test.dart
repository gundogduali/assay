import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/json_values.dart';

/// `suppression_requires_justification` cannot be suppressed in `check`:
/// assay's engine ignores a suppression that names the rule, with the
/// prefix `assay/` or by its name alone, and a blanket form that covers it,
/// and always judges it.
///
/// Each file of the fixture project holds one suppression without a
/// justification and one or two ways of trying to silence the rule that
/// reports it.
/// In the analyzer host every one of those ways works; that is the one place
/// where the two hosts differ on suppressions, and it is decided.
void main() {
  Future<({int exitCode, String out, String err})> check([
    List<String> arguments = const [],
  ]) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final exitCode = await runAssay(
      ['check', ...arguments],
      CommandEnvironment(
        workingDirectory: fixtureProject('unsuppressible_project'),
        out: out,
        err: err,
      ),
    );
    return (exitCode: exitCode, out: '$out', err: '$err');
  }

  group('check, on a fixture project that tries to silence '
      'suppression_requires_justification,', () {
    test('still reports each suppression without a justification: under a '
        'justified suppression of the rule for the whole file, under one '
        'for one location, each with the prefix and by the name alone, and '
        'under a blanket form', () async {
      final run = await check();

      expect(rowsOfBox(run.out, 'Violations').skip(2), [
        'lib/bare_name.dart  1 violation',
        'x  7:3   suppression_requires_justification  blocking',
        '',
        'lib/blanket_form.dart  1 violation',
        'x  5:24  suppression_requires_justification  blocking',
        '',
        'lib/for_file.dart  1 violation',
        'x  5:24  suppression_requires_justification  blocking',
        '',
        'lib/for_one_location.dart  1 violation',
        'x  4:3   suppression_requires_justification  blocking',
      ]);
      expect(
        rowsOfBox(run.out, 'Rules')[2],
        'suppression_requires_justification  blocking      4',
      );
      expect(rowsOfBox(run.out, 'x FAIL'), [
        '4 blocking * 0 advisory * 4 of 5 files',
        '-> Next: fix the blocking violations, then run `assay check` again.',
      ]);
      expect(run.err, isEmpty);
    });

    test('fails', () async {
      expect((await check()).exitCode, 1);
    });

    test('still records the suppressions that name the rule, and still '
        'hides what the other suppressions name', () async {
      final run = await check(['--reporter', 'json']);
      final result = jsonDecode(run.out) as Map<String, Object?>;

      expect(
        [
          for (final recorded in jsonList(result['suppressions']))
            if (recorded case {
              'file': final String file,
              'line': final int line,
              'codes': final List<Object?> codes,
              'justified': final bool justified,
            })
              '$file:$line ${codes.join(',')} '
                  '${justified ? 'justified' : 'not justified'}',
        ],
        [
          'lib/bare_name.dart:2 suppression_requires_justification justified',
          'lib/bare_name.dart:6 suppression_requires_justification justified',
          'lib/bare_name.dart:7 avoid_non_null_assertion not justified',
          'lib/blanket_form.dart:2 type=lint justified',
          'lib/blanket_form.dart:5 type=lint not justified',
          'lib/for_file.dart:2 assay/suppression_requires_justification '
              'justified',
          'lib/for_file.dart:5 assay/avoid_non_null_assertion not justified',
          'lib/for_one_location.dart:3 '
              'assay/suppression_requires_justification justified',
          'lib/for_one_location.dart:4 assay/avoid_non_null_assertion '
              'not justified',
          'lib/justified.dart:3 assay/avoid_non_null_assertion justified',
        ],
      );
      expect([
        for (final violation in jsonList(result['violations']))
          if (violation case {'rule': final String rule}) rule,
      ], everyElement('suppression_requires_justification'));
    });
  });
}
