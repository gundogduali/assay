import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `suppression_requires_justification`. They
/// state the same places as the own-harness tests in
/// `suppression_requires_justification_test.dart`; the two files are kept in
/// step. The last group is the exception: it states the one place where the
/// two hosts differ on purpose.
void main() {
  const rule = SuppressionRequiresJustification();

  /// The range of the suppression comment [text], which starts at
  /// [line]:[column].
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

  group('suppression_requires_justification reports in the analyzer '
      'host', () {
    test('a suppression with no comment on the line directly above it, with '
        'the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int length(String? text) {
  // ignore: unused_local_variable
  final copy = text;
  return 0;
}
''',
          [at(2, 3, '// ignore: unused_local_variable')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a suppression at the end of a code line with no comment line '
        'directly above that line', () async {
      await expectViolations(
        '''
int length(String? text) {
  final copy = text; // ignore: unused_local_variable
  return 0;
}
''',
        [at(2, 22, '// ignore: unused_local_variable')],
      );
    });

    test('a suppression for the whole file with no comment on the line '
        'directly above it', () async {
      await expectViolations(
        '''
// ignore_for_file: unused_element

int _count = 0;
''',
        [at(1, 1, '// ignore_for_file: unused_element')],
      );
    });

    test('a suppression under a documentation comment, under a blank line '
        'and under another suppression', () async {
      await expectViolations(
        '''
/// The number of items.
// ignore: unused_element
int _count = 0;

// The helper is kept for the next release.

// ignore: unused_element
int _spare = 0;

// Both names are part of the generated interface.
// ignore_for_file: unused_element
// ignore_for_file: non_constant_identifier_names
''',
        [
          at(2, 1, '// ignore: unused_element'),
          at(7, 1, '// ignore: unused_element'),
          at(12, 1, '// ignore_for_file: non_constant_identifier_names'),
        ],
      );
    });

    test('a suppression under a comment that has no text, and under a '
        'comment at the end of a code line', () async {
      await expectViolations(
        '''
//
// ignore: unused_element
int _count = 0;

var ready = false; // Set by the loader.
// ignore: unused_element
int _spare = 0;
''',
        [
          at(2, 1, '// ignore: unused_element'),
          at(6, 1, '// ignore: unused_element'),
        ],
      );
    });

    test('a suppression of an SDK lint, of a rule of assay, of a rule of '
        'another plugin and a blanket form alike', () async {
      await expectViolations(
        '''
var first = 1; // ignore: prefer_final_fields
var second = 2; // ignore: assay/avoid_global_mutable_state
var third = 3; // ignore: other_plugin/some_rule
var fourth = 4; // ignore: unused_element, assay/avoid_dynamic

// ignore: type=lint
var fifth = 5;
''',
        [
          at(1, 16, '// ignore: prefer_final_fields'),
          at(2, 17, '// ignore: assay/avoid_global_mutable_state'),
          at(3, 16, '// ignore: other_plugin/some_rule'),
          at(4, 17, '// ignore: unused_element, assay/avoid_dynamic'),
          at(6, 1, '// ignore: type=lint'),
        ],
      );
    });
    test('a suppression in a file with Windows line ends, up to the end of '
        'the comment', () async {
      await expectViolations(
        '// The helper is kept for the next release.\r\n'
        '// ignore: unused_element\r\n'
        'int _spare = 0;\r\n'
        '\r\n'
        '// ignore: unused_element\r\n'
        'int _other = 0;\r\n',
        [at(5, 1, '// ignore: unused_element')],
      );
    });
  });

  group('suppression_requires_justification does not report in the '
      'analyzer host', () {
    test('a suppression with a plain comment on the line directly above it: '
        'for one location, at the end of a code line and for the whole '
        'file', () async {
      await expectViolations('''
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
''', const []);
    });

    test('two suppressions for one line that each have a justification of '
        'their own', () async {
      await expectViolations('''
// The name is part of the generated interface.
// ignore: non_constant_identifier_names
// The helper is kept for the next release.
int _Legacy = 0; // ignore: unused_element
''', const []);
    });

    test('a suppression under a block comment that has the line directly '
        'above to itself', () async {
      await expectViolations('''
/* The helper is kept for the next release. */
// ignore: unused_element
int _spare = 0;

/*
 * The second helper is kept for the next release.
 */
// ignore: unused_element
int _other = 0;
''', const []);
    });

    test('a justification for what it says: any comment counts', () async {
      await expectViolations('''
// Lorem ipsum.
// ignore: unused_element
int _spare = 0;
''', const []);
    });

    test('the text of a string, a block comment, a comment that only '
        'mentions a suppression, or a suppression comment that names no '
        'code', () async {
      await expectViolations('''
const hint = '// ignore: unused_element';

/* ignore: unused_element */
int count = 0;

// Use ignore: unused_element with care.
int spare = 0;

// ignore:
int third = 0;
''', const []);
    });
  });

  // The one place where the two hosts differ on suppressions. Do
  // not "fix" these tests: assay's engine ignores a suppression that names
  // this rule and a blanket form that covers it, and always judges the rule;
  // the analyzer applies suppressions itself, before assay sees them, so in
  // the editor and in the standard analysis command such a suppression
  // silences the rule. The own-harness tests state the engine's half, on the
  // same source where the source can be the same.
  group('suppression_requires_justification, in the analyzer host, is '
      'silenced by a suppression of itself (the documented divergence from '
      "assay's engine):", () {
    test('by a blanket form, for one location or for the whole file, where '
        'the engine reports 5:22 of the same source', () async {
      await expectViolations('''
// This file is generated.
// ignore_for_file: type=lint

int length(String? text) {
  final copy = text; // ignore: type=lint, unused_local_variable
  return 0;
}
''', const []);
    });

    // The rule-testing package runs a rule outside a plugin, so it knows no
    // plugin name: it honours the unprefixed form of the rule's name where
    // the analysis server honours `assay/suppression_requires_justification`.
    // The test of the standard analysis command states the prefixed form
    // against the real analysis server.
    test('by a suppression for the whole file that names it', () async {
      await expectViolations('''
// This file is generated.
// ignore_for_file: suppression_requires_justification

int length(String? text) {
  final copy = text; // ignore: unused_local_variable
  return 0;
}
''', const []);
    });

    test('by a suppression for one location that names it', () async {
      await expectViolations('''
int length(String? text) {
  // The next suppression is left without a reason for now.
  // ignore: suppression_requires_justification
  // ignore: unused_local_variable
  final copy = text;
  return 0;
}
''', const []);
    });
  });
}
