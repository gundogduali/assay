/// Which suppressions of a changed file are new suppressions: the
/// comparison of the file as it is with its before-state, in memory.
library;

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

const _file = 'lib/a.dart';

/// The new suppressions of [_file], which holds [now] and held [before],
/// each as `<line> <codes>`.
List<String> _newIn(String now, {required String before}) =>
    _newAgainst(now, BeforeText(before));

/// The new suppressions of [_file], which holds [now], against the
/// before-state [before], each as `<line> <codes>`.
List<String> _newAgainst(String now, BeforeState before) => [
  for (final added in newSuppressionsOf(
    file: _file,
    now: placedSuppressionsOf(now),
    before: before,
  ))
    '${added.suppression.line} ${added.suppression.codes.join(', ')}',
];

void main() {
  group('a suppression in a changed file', () {
    test('is new when the before-state holds none with the codes it names '
        'on the line it applies to, and not when it was there', () {
      const before =
          '// The channel gives no type.\n'
          '// ignore: assay/avoid_dynamic\n'
          'dynamic fromChannel = 1;\n'
          'int lengthOf(String? text) => text!.length;\n';
      const now =
          '// The channel gives no type.\n'
          '// ignore: assay/avoid_dynamic\n'
          'dynamic fromChannel = 1;\n'
          '// ignore: assay/avoid_non_null_assertion\n'
          'int lengthOf(String? text) => text!.length;\n';

      final found = newSuppressionsOf(
        file: _file,
        now: placedSuppressionsOf(now),
        before: const BeforeText(before),
      );

      expect(_newIn(now, before: before), ['4 assay/avoid_non_null_assertion']);
      expect(found.single.file, _file);
      expect(found.single.suppression.isJustified, isFalse);
    });

    test('is not new when it only moved: lines were added and removed '
        'around it', () {
      const before =
          'int one = 1;\n'
          'int two = 2;\n'
          '// The channel gives no type.\n'
          '// ignore: assay/avoid_dynamic\n'
          'dynamic fromChannel = 1;\n'
          'dynamic late = 2; // ignore: assay/avoid_dynamic\n';
      const now =
          'dynamic late = 2; // ignore: assay/avoid_dynamic\n'
          'int zero = 0;\n'
          '\n'
          '// The channel gives no type.\n'
          '// ignore: assay/avoid_dynamic\n'
          '  dynamic   fromChannel = 1;\n';

      expect(_newIn(now, before: before), isEmpty);
    });

    test('is new when the list of the codes it names changed', () {
      const before =
          '// ignore: assay/avoid_dynamic\n'
          'dynamic length(String? text) => text!.length;\n';
      const now =
          '// ignore: assay/avoid_dynamic, assay/avoid_non_null_assertion\n'
          'dynamic length(String? text) => text!.length;\n';

      expect(_newIn(now, before: before), [
        '1 assay/avoid_dynamic, assay/avoid_non_null_assertion',
      ]);
      expect(_newIn(before, before: now), ['1 assay/avoid_dynamic']);
    });

    test('is new when the line it applies to was edited', () {
      const before =
          '// ignore: assay/avoid_dynamic\n'
          'dynamic fromChannel = 1;\n';
      const now =
          '// ignore: assay/avoid_dynamic\n'
          'dynamic fromAnotherChannel = 1;\n';

      expect(_newIn(now, before: before), ['1 assay/avoid_dynamic']);
    });

    test('is not new when only its justification was added or removed', () {
      const unjustified =
          '// ignore: assay/avoid_dynamic\n'
          'dynamic fromChannel = 1;\n';
      const justified =
          '// The channel gives no type.\n'
          '// ignore: assay/avoid_dynamic\n'
          'dynamic fromChannel = 1;\n';

      expect(_newIn(justified, before: unjustified), isEmpty);
      expect(_newIn(unjustified, before: justified), isEmpty);
    });

    test('is told from an identical one by its position among them: of '
        'two alike of which the change added one, one is new, and it is '
        'the later one', () {
      const one =
          'void first(List<Object?> items) {\n'
          '  // ignore: assay/avoid_dynamic\n'
          '  for (final dynamic item in items) {}\n'
          '}\n';
      const two =
          '$one'
          'void second(List<Object?> items) {\n'
          '  // ignore: assay/avoid_dynamic\n'
          '  for (final dynamic item in items) {}\n'
          '}\n';

      expect(_newIn(two, before: one), ['6 assay/avoid_dynamic']);
      expect(_newIn(one, before: two), isEmpty);
      expect(_newIn(two, before: two), isEmpty);
    });

    test('for the whole file is new when the change added it, and not '
        'when it was there and moved', () {
      const without = 'dynamic fromChannel = 1;\n';
      const withOne =
          '// The file mirrors a channel.\n'
          '// ignore_for_file: assay/avoid_dynamic\n'
          'dynamic fromChannel = 1;\n';
      const moved =
          'library;\n'
          '\n'
          '// ignore_for_file: assay/avoid_dynamic\n'
          'dynamic fromAnotherChannel = 1;\n';

      expect(_newIn(withOne, before: without), ['2 assay/avoid_dynamic']);
      expect(_newIn(moved, before: withOne), isEmpty);
    });

    test('for the whole file is not the one for one location that names '
        'the same codes: widening it is a new suppression', () {
      // The suppression for one location applies to the line after the
      // last, which holds nothing.
      const forOneLocation =
          'dynamic fromChannel = 1;\n'
          '// ignore: assay/avoid_dynamic\n';
      const forTheFile =
          'dynamic fromChannel = 1;\n'
          '// ignore_for_file: assay/avoid_dynamic\n';

      expect(_newIn(forTheFile, before: forOneLocation), [
        '2 assay/avoid_dynamic',
      ]);
      expect(_newIn(forOneLocation, before: forTheFile), [
        '2 assay/avoid_dynamic',
      ]);
    });

    test('is not new when the codes it names were only put in another '
        'order', () {
      const before =
          '// ignore: assay/avoid_dynamic, assay/avoid_non_null_assertion\n'
          'dynamic length(String? text) => text!.length;\n';
      const now =
          '// ignore: assay/avoid_non_null_assertion, assay/avoid_dynamic\n'
          'dynamic length(String? text) => text!.length;\n';

      expect(_newIn(now, before: before), isEmpty);
    });
  });

  group('against a before-state', () {
    const now =
        '// ignore_for_file: unused_element\n'
        '\n'
        '// The channel gives no type.\n'
        '// ignore: assay/avoid_dynamic\n'
        'dynamic fromChannel = 1;\n'
        '// ignore: assay/avoid_non_null_assertion\n'
        'int lengthOf(String? text) => text!.length;\n';
    const all = [
      '1 unused_element',
      '4 assay/avoid_dynamic',
      '6 assay/avoid_non_null_assertion',
    ];

    test('that is none, of a file that did not exist before, every '
        'suppression in the file is new', () {
      expect(_newAgainst(now, const NoBeforeState()), all);
    });

    test('that is not known every suppression in the file is new', () {
      expect(_newAgainst(now, const UnknownBeforeState()), all);
    });

    test('that holds the suppressions the file held, as the session '
        'ledger keeps them, a suppression is new or not as against the '
        'text they were in', () {
      const before =
          'int zero = 0;\n'
          '// ignore_for_file: unused_element\n'
          '// ignore: assay/avoid_dynamic\n'
          'dynamic fromChannel = 1;\n'
          'int lengthOf(String? text) => text!.length;\n';

      expect(
        _newAgainst(now, BeforeSuppressions(placedSuppressionsOf(before))),
        ['6 assay/avoid_non_null_assertion'],
      );
      expect(_newAgainst(now, BeforeSuppressions(const [])), all);
    });
  });

  group('the identity of a suppression', () {
    const text =
        '// ignore: assay/avoid_dynamic\n'
        'dynamic fromChannel = 1;\n';

    List<SuppressionIdentity> identitiesIn(String file, String text) =>
        suppressionIdentitiesOf(file, placedSuppressionsOf(text));

    test('names its codes, its file, the digest of the normalised text of '
        'the line it applies to and its position among identical ones', () {
      final identities = identitiesIn(_file, '$text\n$text');

      expect(
        [
          for (final identity in identities)
            (
              identity.codes.join(', '),
              identity.scope,
              identity.file,
              identity.lineDigest,
              identity.ordinal,
            ),
        ],
        [
          for (final ordinal in [0, 1])
            (
              'assay/avoid_dynamic',
              SuppressionScope.line,
              _file,
              lineDigestOf('dynamic fromChannel = 1;'),
              ordinal,
            ),
        ],
      );
      expect(identities.first, isNot(identities.last));
      expect(identities.first.published, matches(r'^[0-9a-f]{64}$'));
    });

    test('stays when the suppression moves in its file, and is another one '
        'in another file', () {
      final identity = identitiesIn(_file, text).single;

      expect(identitiesIn(_file, 'int zero = 0;\n\n$text').single, identity);
      expect(identitiesIn('lib/b.dart', text).single, isNot(identity));
    });

    test('is what a new suppression carries, in its published form', () {
      final found = newSuppressionsOf(
        file: _file,
        now: placedSuppressionsOf(text),
        before: const NoBeforeState(),
      );

      expect(found.single.identity, identitiesIn(_file, text).single.published);
    });
  });
}
