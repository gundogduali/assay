import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/violations.dart';

/// A result of a cross-file check that stood when the mark was taken.
final ResultViolation _standing = crossFileIn('lib/old.dart', line: 3);

/// A result of a cross-file check that the change caused.
final ResultViolation _new = crossFileIn('lib/untouched.dart', line: 7);

/// The cross-file mark of a project in which [_standing] stood.
final _mark = CrossFileMark.ofResults([_standing.fingerprint]);

void main() {
  group('the cross-file mark of the change', () {
    test('is what the result of a judgement of the change holds as the '
        'results that stood, and the full report lists both results', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          wholeProject: WholeProjectResults(violations: [_standing, _new]),
          standing: _mark,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      final standing = outcome.result.gate?.standing;
      expect(standing?.contains(_standing.fingerprint), isTrue);
      expect(standing?.contains(_new.fingerprint), isFalse);
      expect(
        outcome.fullReport,
        allOf(contains('lib/old.dart'), contains('lib/untouched.dart')),
      );
    });

    test('is not read in the project judgement', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart'), judged('lib/old.dart')],
          wholeProject: WholeProjectResults(violations: [_standing]),
          standing: _mark,
        ).input,
      );

      expect(outcome.result.gate?.standing, CrossFileMark.empty);
      expect(outcome.fullReport, contains('lib/old.dart'));
    });
  });
}
