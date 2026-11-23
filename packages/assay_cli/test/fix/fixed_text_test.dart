import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/violations.dart';

void main() {
  /// A fix of a violation on [line] that writes [edits], given as
  /// `(offset, length, replacement)`, the last place first.
  ProposedFix fixOf(int line, List<(int, int, String)> edits) => ProposedFix(
    violation: violationIn('lib/a.dart', line: line),
    description: 'A test fix',
    edits: [
      for (final (offset, length, replacement) in edits)
        FixEdit(offset: offset, length: length, replacement: replacement),
    ],
  );

  group('applying fixes to a text', () {
    test('applies several fixes to one text in one pass, each placed by the '
        'text as it was given', () {
      const text = 'aaa bbb ccc';
      final first = fixOf(1, [(0, 3, 'A')]);
      final second = fixOf(1, [(4, 3, 'BBBBB')]);
      final third = fixOf(1, [(8, 3, '')]);

      final fixed = applyFixes(text, [first, second, third]);

      expect(fixed.text, 'A BBBBB ');
      expect(fixed.applied, [first, second, third]);
      expect(fixed.leftOver, isEmpty);
    });

    test('applies a fix with edits in several places whole', () {
      final fix = fixOf(1, [(8, 0, ')'), (0, 0, '(')]);

      expect(applyFixes('aaa bbb ', [fix]).text, '(aaa bbb )');
    });

    test('leaves a fix that overlaps a fix given before it for the next '
        'run, whole: none of its edits is applied', () {
      const text = 'aaa bbb ccc';
      final first = fixOf(1, [(0, 7, 'X')]);
      final overlapping = fixOf(2, [(8, 3, 'C'), (4, 3, 'B')]);

      final fixed = applyFixes(text, [first, overlapping]);

      expect(fixed.text, 'X ccc');
      expect(fixed.applied, [first]);
      expect(fixed.leftOver, [overlapping]);
    });

    test('takes two insertions at one place for an overlap, as their order '
        'would be a guess', () {
      final first = fixOf(1, [(3, 0, '1')]);
      final second = fixOf(1, [(3, 0, '2')]);

      final fixed = applyFixes('aaabbb', [first, second]);

      expect(fixed.text, 'aaa1bbb');
      expect(fixed.leftOver, [second]);
    });

    test('applies an edit that two fixes share once, and both fixes, as '
        'where the fixes of two violations add the same line at one '
        'place', () {
      final first = fixOf(1, [(3, 0, '!')]);
      final second = fixOf(2, [(3, 0, '!')]);
      final more = fixOf(3, [(6, 0, '?'), (3, 0, '!')]);

      final fixed = applyFixes('aaabbb', [first, second, more]);

      expect(fixed.text, 'aaa!bbb?');
      expect(fixed.applied, [first, second, more]);
      expect(fixed.leftOver, isEmpty);
    });

    test('takes an insertion inside what another fix replaces for an '
        'overlap', () {
      final replacing = fixOf(1, [(1, 4, 'X')]);
      final inserting = fixOf(1, [(3, 0, '!')]);

      final fixed = applyFixes('abcdef', [replacing, inserting]);

      expect(fixed.text, 'aXf');
      expect(fixed.leftOver, [inserting]);
    });

    test('applies two fixes that only touch both, an insertion at the start '
        'of a deletion before it', () {
      final deleting = fixOf(1, [(3, 3, '')]);
      final inserting = fixOf(1, [(3, 0, '-')]);
      final before = fixOf(1, [(0, 3, 'A')]);

      final fixed = applyFixes('aaabbbccc', [deleting, inserting, before]);

      expect(fixed.text, 'A-ccc');
      expect(fixed.leftOver, isEmpty);
    });

    test('applies a fix with no edit as no fix', () {
      final empty = fixOf(1, const []);

      final fixed = applyFixes('text', [empty]);

      expect(fixed.text, 'text');
      expect(fixed.applied, isEmpty);
      expect(fixed.leftOver, isEmpty);
    });
  });
}
