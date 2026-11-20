import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';

/// `suppression_requires_justification` cannot be suppressed in `check`
///: assay's engine ignores a suppression that names the rule, and
/// a blanket form that covers it, and always judges it.
///
/// Each file of the fixture project holds one suppression without a
/// justification and one way of trying to silence the rule that reports it.
/// In the analyzer host every one of those ways works; that is the one place
/// where the two hosts differ on suppressions, and it is decided.
void main() {
  // The rules of the fixture's options file. The rule registry lists the
  // rule under test once presets exist.
  final rules = RuleRegistry(const [
    AvoidNonNullAssertion(),
    SuppressionRequiresJustification(),
  ]);

  Future<({int exitCode, String out, String err})> check([
    List<String> arguments = const [],
  ]) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final exitCode = await runAssay(
      ['check', ...arguments],
      workingDirectory: fixtureProject('unsuppressible_project'),
      out: out,
      err: err,
      rules: rules,
    );
    return (exitCode: exitCode, out: '$out', err: '$err');
  }

  group('check, on a fixture project that tries to silence '
      'suppression_requires_justification,', () {
    test('still reports each suppression without a justification: under a '
        'justified suppression of the rule for the whole file, under one '
        'for one location and under a blanket form', () async {
      final run = await check();

      const message =
          'This suppression has no justification: the line directly above '
          'it is not a plain comment that says why it is needed.';
      const howToFix =
          'fix: Fix what the suppression hides and delete it, or write the '
          "reason in a '//' comment on the line directly above the "
          'suppression (above the code line, when the suppression ends '
          'one); each suppression needs its own.';
      expect(run.out, '''
lib/blanket_form.dart
  5:24  blocking  suppression_requires_justification  $message
        $howToFix

lib/for_file.dart
  5:24  blocking  suppression_requires_justification  $message
        $howToFix

lib/for_one_location.dart
  4:3  blocking  suppression_requires_justification  $message
       $howToFix

check of the project: fail. 3 blocking, 0 advisory; 4 files judged, 0 not judged; rules switched off: none.
''');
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
          for (final recorded in result['suppressions']! as List<Object?>)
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
        for (final violation in result['violations']! as List<Object?>)
          if (violation case {'rule': final String rule}) rule,
      ], everyElement('suppression_requires_justification'));
    });
  });
}
