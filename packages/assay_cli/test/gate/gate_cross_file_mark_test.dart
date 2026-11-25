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

    test('holds a duplicated region that stood as such when the change adds '
        'a copy of its code, and the result keeps the places of each '
        'region', () {
      final standing = duplicatedIn(
        'lib/a.dart',
        copies: [placeIn('lib/b.dart'), placeIn('lib/c.dart', line: 30)],
      );
      final copied = duplicatedIn(
        'lib/c.dart',
        line: 30,
        copies: [placeIn('lib/a.dart', line: 5), placeIn('lib/b.dart')],
      );

      final outcome = decideGate(
        InputParts(
          files: [judged('lib/c.dart')],
          changedFiles: ['lib/c.dart'],
          wholeProject: WholeProjectResults(violations: [standing, copied]),
          standing: CrossFileMark.ofResults([standing.fingerprint]),
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      final held = outcome.result.gate?.standing;
      expect(held?.contains(standing.fingerprint), isTrue);
      expect(held?.contains(copied.fingerprint), isFalse);
      expect(
        {
          for (final violation in outcome.result.violations)
            violation.file: violation.relatedPlaces,
        },
        {
          'lib/a.dart': [
            placeIn('lib/b.dart'),
            placeIn('lib/c.dart', line: 30),
          ],
          'lib/c.dart': [placeIn('lib/a.dart', line: 5), placeIn('lib/b.dart')],
        },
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
