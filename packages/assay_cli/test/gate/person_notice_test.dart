/// What the gate tells the person, and not the agent, at turn end: the
/// text of each notice.
library;

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

void main() {
  group('the notice of a gate that could not run', () {
    test('says so in its first line with the reason, then that the change '
        'of the turn was not judged, then what the person can do', () {
      final notice = couldNotRunNotice(
        'The standard analysis command gave no report (exit code 64: No '
        'pubspec.).',
        next: 'run `assay gate --scope changed` in the project.',
      );

      expect(
        notice,
        'assay gate: COULD NOT RUN - The standard analysis command gave no '
        'report (exit code 64: No pubspec.).\n'
        'The change of this turn was not judged.\n'
        'Next: run `assay gate --scope changed` in the project.',
      );
    });

    test('has no line on what to do where nothing is known to do', () {
      expect(
        couldNotRunNotice('Something failed.'),
        'assay gate: COULD NOT RUN - Something failed.\n'
        'The change of this turn was not judged.',
      );
    });

    test('holds the reason in one line, whatever the reason holds', () {
      final notice = couldNotRunNotice(
        'Bad state: no element\r\n#0  first (dart:core)\n\n  #1  main\t(a)',
      );

      expect(
        notice.split('\n').first,
        'assay gate: COULD NOT RUN - Bad state: no element #0 first '
        '(dart:core) #1 main (a)',
      );
      expect(notice.split('\n'), hasLength(2));
    });

    test('is never longer than its budget, which is far below the 10,000 '
        'characters an agent may cut a message for the person at: a reason '
        'that is longer is cut, and says so', () {
      final notice = couldNotRunNotice(
        List.filled(4000, 'word').join(' '),
        next: 'run it by hand.',
      );

      expect(personNoticeBudget, lessThan(2000));
      expect(notice.length, lessThanOrEqualTo(personNoticeBudget));
      expect(notice.split('\n'), hasLength(3));
      expect(notice.split('\n').first, endsWith(' ...'));
      expect(notice, endsWith('\nNext: run it by hand.'));
    });
  });
}
