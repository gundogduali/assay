import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = SuppressionRequiresJustification();

  /// A violation that covers the suppression comment [text], which starts at
  /// [line]:[column].
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'suppression_requires_justification',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('suppression_requires_justification declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'suppression_requires_justification');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
    });

    test('no rule parameter beyond the common two', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude'],
      );
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(
        rule.documentationAddress.pathSegments.last,
        'suppression_requires_justification',
      );
    });
  });

  group('suppression_requires_justification reports', () {
    test('a suppression with no comment on the line directly above it, with '
        'the message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
int length(String? text) {
  // ignore: unused_local_variable
  final copy = text;
  return 0;
}
''');

      expect(violations, [
        reportedAt(2, 3, '// ignore: unused_local_variable'),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a suppression at the end of a code line with no comment line '
        'directly above that line', () async {
      final violations = await violationsOf(rule, '''
int length(String? text) {
  final copy = text; // ignore: unused_local_variable
  return 0;
}
''');

      expect(violations, [
        reportedAt(2, 22, '// ignore: unused_local_variable'),
      ]);
    });

    test('a suppression for the whole file with no comment on the line '
        'directly above it', () async {
      final violations = await violationsOf(rule, '''
// ignore_for_file: unused_element

int _count = 0;
''');

      expect(violations, [
        reportedAt(1, 1, '// ignore_for_file: unused_element'),
      ]);
    });

    test('a suppression under a documentation comment, under a blank line '
        'and under another suppression', () async {
      final violations = await violationsOf(rule, '''
/// The number of items.
// ignore: unused_element
int _count = 0;

// The helper is kept for the next release.

// ignore: unused_element
int _spare = 0;

// Both names are part of the generated interface.
// ignore_for_file: unused_element
// ignore_for_file: non_constant_identifier_names
''');

      expect(violations, [
        reportedAt(2, 1, '// ignore: unused_element'),
        reportedAt(7, 1, '// ignore: unused_element'),
        reportedAt(12, 1, '// ignore_for_file: non_constant_identifier_names'),
      ]);
    });

    test('a suppression under a comment that has no text, and under a '
        'comment at the end of a code line', () async {
      final violations = await violationsOf(rule, '''
//
// ignore: unused_element
int _count = 0;

var ready = false; // Set by the loader.
// ignore: unused_element
int _spare = 0;
''');

      expect(violations, [
        reportedAt(2, 1, '// ignore: unused_element'),
        reportedAt(6, 1, '// ignore: unused_element'),
      ]);
    });

    test('a suppression of an SDK lint, of a rule of assay, of a rule of '
        'another plugin and a blanket form alike', () async {
      final violations = await violationsOf(rule, '''
var first = 1; // ignore: prefer_final_fields
var second = 2; // ignore: assay/avoid_global_mutable_state
var third = 3; // ignore: other_plugin/some_rule
var fourth = 4; // ignore: unused_element, assay/avoid_dynamic

// ignore: type=lint
var fifth = 5;
''');

      expect(violations, [
        reportedAt(1, 16, '// ignore: prefer_final_fields'),
        reportedAt(2, 17, '// ignore: assay/avoid_global_mutable_state'),
        reportedAt(3, 16, '// ignore: other_plugin/some_rule'),
        reportedAt(4, 17, '// ignore: unused_element, assay/avoid_dynamic'),
        reportedAt(6, 1, '// ignore: type=lint'),
      ]);
    });
    test('a suppression in a file with Windows line ends, up to the end of '
        'the comment', () async {
      final violations = await violationsOf(
        rule,
        '// The helper is kept for the next release.\r\n'
        '// ignore: unused_element\r\n'
        'int _spare = 0;\r\n'
        '\r\n'
        '// ignore: unused_element\r\n'
        'int _other = 0;\r\n',
      );

      expect(violations, [reportedAt(5, 1, '// ignore: unused_element')]);
    });
  });

  group('suppression_requires_justification does not report', () {
    test('a suppression with a plain comment on the line directly above it: '
        'for one location, at the end of a code line and for the whole '
        'file', () async {
      final violations = await violationsOf(rule, '''
// The file mirrors a wire format whose names are fixed.
// ignore_for_file: non_constant_identifier_names

int length(String? text) {
  // The copy is read by the debugger only.
  // ignore: unused_local_variable
  final copy = text;
  // The second copy is read by the debugger only.
  final other = text; // ignore: unused_local_variable
  return 0;
}
''');

      expect(violations, isEmpty);
    });

    test('two suppressions for one line that each have a justification of '
        'their own', () async {
      final violations = await violationsOf(rule, '''
// The name is part of the generated interface.
// ignore: non_constant_identifier_names
// The helper is kept for the next release.
int _Legacy = 0; // ignore: unused_element
''');

      expect(violations, isEmpty);
    });

    test('a suppression under a block comment that has the line directly '
        'above to itself', () async {
      final violations = await violationsOf(rule, '''
/* The helper is kept for the next release. */
// ignore: unused_element
int _spare = 0;

/*
 * The second helper is kept for the next release.
 */
// ignore: unused_element
int _other = 0;
''');

      expect(violations, isEmpty);
    });

    test('a justification for what it says: any comment counts', () async {
      final violations = await violationsOf(rule, '''
// Lorem ipsum.
// ignore: unused_element
int _spare = 0;
''');

      expect(violations, isEmpty);
    });

    test('the text of a string, a block comment, a comment that only '
        'mentions a suppression, or a suppression comment that names no '
        'code', () async {
      final violations = await violationsOf(rule, '''
const hint = '// ignore: unused_element';

/* ignore: unused_element */
int count = 0;

// Use ignore: unused_element with care.
int spare = 0;

// ignore:
int third = 0;
''');

      expect(violations, isEmpty);
    });
  });

  group("suppression_requires_justification, in assay's engine,", () {
    const unjustified = '''
int length(String? text) {
  final copy = text; // ignore: unused_local_variable
  return 0;
}
''';
    final place = reportedAt(2, 22, '// ignore: unused_local_variable');

    test('is not silenced by a suppression for the whole file that names it, '
        'justified or not', () async {
      final justified = await violationsOf(rule, '''
// This file is generated.
// ignore_for_file: assay/suppression_requires_justification
$unjustified''');
      final bare = await violationsOf(rule, '''
// ignore_for_file: assay/suppression_requires_justification
$unjustified''');

      expect(justified, [
        reportedAt(4, 22, '// ignore: unused_local_variable'),
      ]);
      expect(bare, [
        reportedAt(
          1,
          1,
          '// ignore_for_file: assay/suppression_requires_justification',
        ),
        reportedAt(3, 22, '// ignore: unused_local_variable'),
      ]);
    });

    test('is not silenced by a suppression for one location that names '
        'it', () async {
      final violations = await violationsOf(rule, '''
int length(String? text) {
  // The next suppression is left without a reason for now.
  // ignore: assay/suppression_requires_justification
  // ignore: unused_local_variable
  final copy = text;
  return 0;
}
''');

      expect(violations, [
        reportedAt(4, 3, '// ignore: unused_local_variable'),
      ]);
    });

    test('is not silenced by a blanket form, for one location or for the '
        'whole file', () async {
      final violations = await violationsOf(rule, '''
// This file is generated.
// ignore_for_file: type=lint

int length(String? text) {
  final copy = text; // ignore: type=lint, unused_local_variable
  return 0;
}
''');

      expect(violations, [
        reportedAt(5, 22, '// ignore: type=lint, unused_local_variable'),
      ]);
    });

    test('is silent when the project switches it off, which is a change of '
        'configuration and not a suppression', () async {
      final violations = await violationsOf(
        rule,
        unjustified,
        parameters: {'enabled': false},
      );

      expect(violations, isEmpty);
    });

    test('is silent in a path the project excludes from it', () async {
      final excluded = await violationsOf(
        rule,
        unjustified,
        parameters: {
          'exclude': ['lib/generated/**'],
        },
        placed: const Placed(path: 'lib/generated/source.dart'),
      );
      final judged = await violationsOf(
        rule,
        unjustified,
        parameters: {
          'exclude': ['lib/generated/**'],
        },
      );

      expect(excluded, isEmpty);
      expect(judged, [place]);
    });
  });
}
