import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/violations.dart';

/// A result of a cross-file check that stood when the session was first
/// observed.
final ResultViolation _standing = crossFileIn('lib/old.dart', line: 3);

/// A result of a cross-file check that the session's change caused.
final ResultViolation _new = crossFileIn('lib/untouched.dart', line: 7);

/// The cross-file mark of a session in which [_standing] stood.
final _mark = CrossFileMark.ofResults([_standing.fingerprint]);

void main() {
  group('the cross-file mark of a session', () {
    test('keeps a result that stood when the session was first observed out '
        'of the message of a passing gate at turn end, which hands over only '
        'the new one, and the full report lists both', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          wholeProject: WholeProjectResults(violations: [_standing, _new]),
          standing: _mark,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.pass);
      expect(outcome.message.deliver, isTrue);
      expect(
        outcome.message.text,
        allOf(
          contains('1 whole-project result'),
          contains('Whole project (1 new)'),
          contains('lib/untouched.dart\n  7:1 unused_code'),
          isNot(contains('lib/old.dart')),
        ),
      );
      expect(outcome.delivered.keys, [_new.fingerprint.published]);
      expect(
        outcome.fullReport,
        allOf(contains('lib/old.dart'), contains('lib/untouched.dart')),
      );
    });

    test('hands nothing over where every result stood', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          wholeProject: WholeProjectResults(violations: [_standing]),
          standing: _mark,
        ).input,
      );

      expect(outcome.message.deliver, isFalse);
      expect(outcome.message.text, contains('Nothing new to hand over.'));
      expect(outcome.delivered, DeliveredRecord.empty);
    });

    test('keeps a result that stood out of the message of a failing gate as '
        'well', () {
      final outcome = decideGate(
        InputParts(
          files: [judged('lib/a.dart')],
          changedFiles: ['lib/a.dart'],
          violations: [violationIn('lib/a.dart')],
          wholeProject: WholeProjectResults(violations: [_standing, _new]),
          standing: _mark,
        ).input,
      );

      expect(outcome.result.verdict, Verdict.fail);
      expect(
        outcome.message.text,
        allOf(
          contains('Whole project (1)'),
          contains('lib/untouched.dart'),
          isNot(contains('lib/old.dart')),
        ),
      );
    });

    test('is not read in the project judgement, which lists every result', () {
      final outcome = decideGate(
        InputParts(
          scope: ResultScope.project,
          files: [judged('lib/a.dart'), judged('lib/old.dart')],
          wholeProject: WholeProjectResults(violations: [_standing]),
          standing: _mark,
        ).input,
      );

      expect(outcome.message.text, contains('lib/old.dart'));
    });
  });
}
