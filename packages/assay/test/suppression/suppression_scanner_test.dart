import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group('the suppression scanner finds', () {
    test('a suppression at the end of a code line, for that line', () {
      final suppressions = scanSuppressions('''
int length(String? text) {
  return text!.length; // ignore: assay/avoid_non_null_assertion
}
''');

      expect(suppressions, hasLength(1));
      final suppression = suppressions.single;
      expect(suppression.line, 2);
      expect(suppression.column, 24);
      expect(suppression.scope, SuppressionScope.line);
      expect(suppression.appliesToLine, 2);
      expect(suppression.codes, ['assay/avoid_non_null_assertion']);
    });

    test('a suppression on a line of its own, for the next line', () {
      final suppressions = scanSuppressions('''
int length(String? text) {
  // ignore: assay/avoid_non_null_assertion
  return text!.length;
}
''');

      expect(suppressions, hasLength(1));
      final suppression = suppressions.single;
      expect(suppression.line, 2);
      expect(suppression.column, 3);
      expect(suppression.scope, SuppressionScope.line);
      expect(suppression.appliesToLine, 3);
    });

    test('a suppression for the whole file, wherever it stands', () {
      final suppressions = scanSuppressions('''
import 'dart:io';

// ignore_for_file: assay/avoid_non_null_assertion

void main() {}
''');

      expect(suppressions, hasLength(1));
      final suppression = suppressions.single;
      expect(suppression.line, 3);
      expect(suppression.column, 1);
      expect(suppression.scope, SuppressionScope.file);
      expect(suppression.appliesToLine, isNull);
      expect(suppression.codes, ['assay/avoid_non_null_assertion']);
    });

    test('several codes in one comment, in the order written', () {
      final suppressions = scanSuppressions('''
// ignore_for_file: unused_import, assay/avoid_dynamic,dead_code
var value = 1; // ignore: assay/avoid_global_mutable_state , prefer_final_fields
''');

      expect(suppressions.map((suppression) => suppression.codes), [
        ['unused_import', 'assay/avoid_dynamic', 'dead_code'],
        ['assay/avoid_global_mutable_state', 'prefer_final_fields'],
      ]);
    });

    test('prefixed and unprefixed codes, each as written', () {
      final suppressions = scanSuppressions('''
var first = 1; // ignore: assay/avoid_dynamic
var second = 2; // ignore: avoid_dynamic
var third = 3; // ignore: other_plugin/avoid_dynamic
''');

      expect(suppressions.map((suppression) => suppression.codes), [
        ['assay/avoid_dynamic'],
        ['avoid_dynamic'],
        ['other_plugin/avoid_dynamic'],
      ]);
    });

    test('a code in any case, as the analyzer reads it: in lower case', () {
      final suppressions = scanSuppressions('''
var value = 1; // ignore: Unused_Import, assay/Avoid_Dynamic
''');

      expect(suppressions.single.codes, [
        'unused_import',
        'assay/avoid_dynamic',
      ]);
    });

    test('a blanket form that names a whole class of diagnostics', () {
      final suppressions = scanSuppressions('''
// ignore_for_file: type=lint
var value = 1; // ignore: type = Warning, unused_import
''');

      expect(suppressions.map((suppression) => suppression.codes), [
        ['type=lint'],
        ['type=warning', 'unused_import'],
      ]);
    });

    test('the codes before free text, and not the text', () {
      final suppressions = scanSuppressions('''
var first = 1; // ignore: unused_import because the import has an effect
var second = 2; // ignore: dead_code, unused_import - see the note above
''');

      expect(suppressions.map((suppression) => suppression.codes), [
        ['unused_import'],
        ['dead_code', 'unused_import'],
      ]);
    });

    test('every suppression of a file, in source order', () {
      final suppressions = scanSuppressions('''
// ignore_for_file: unused_import
import 'dart:io';

var first = 1; // ignore: assay/avoid_global_mutable_state

// ignore: assay/avoid_global_mutable_state
var second = 2;
// ignore_for_file: dead_code
''');

      expect(
        suppressions.map(
          (suppression) => (suppression.line, suppression.scope),
        ),
        [
          (1, SuppressionScope.file),
          (4, SuppressionScope.line),
          (6, SuppressionScope.line),
          (8, SuppressionScope.file),
        ],
      );
    });

    test('a suppression in source that does not compile', () {
      final suppressions = scanSuppressions('''
int broken( { // ignore: assay/avoid_dynamic
''');

      expect(suppressions.single.codes, ['assay/avoid_dynamic']);
    });
  });

  group('the suppression scanner does not take for a suppression', () {
    test('the text of a string', () {
      final suppressions = scanSuppressions("""
const single = '// ignore: unused_import';
const many = '''
// ignore_for_file: unused_import
''';
""");

      expect(suppressions, isEmpty);
    });

    test('a comment that only mentions a suppression', () {
      final suppressions = scanSuppressions('''
// Use ignore: unused_import with care.
// See // ignore: unused_import in the guide.
/* ignore: unused_import */
var value = 1;
''');

      expect(suppressions, isEmpty);
    });

    test('a suppression comment that names no code', () {
      final suppressions = scanSuppressions('''
// ignore:
// ignore: https://example.invalid/reason
// ignore_for_file: 1st_code
var value = 1;
''');

      expect(suppressions, isEmpty);
    });

    test('a file-level form written as a documentation comment', () {
      final suppressions = scanSuppressions('''
/// ignore_for_file: unused_import
var value = 1;
''');

      expect(suppressions, isEmpty);
    });
  });

  group('the suppression scanner says a suppression', () {
    bool justified(String source) =>
        scanSuppressions(source).single.isJustified;

    test('is justified by a plain comment on the line directly above', () {
      expect(
        justified('''
int length(String? text) {
  // The caller has already tested the text for null.
  // ignore: assay/avoid_non_null_assertion
  return text!.length;
}
'''),
        isTrue,
      );
    });

    test('at the end of a code line is justified by the comment line '
        'directly above that line', () {
      expect(
        justified('''
int length(String? text) {
  // The caller has already tested the text for null.
  return text!.length; // ignore: assay/avoid_non_null_assertion
}
'''),
        isTrue,
      );
    });

    test('for the whole file is justified the same way', () {
      expect(
        justified('''
// This file mirrors a wire format that has no types.
// ignore_for_file: assay/avoid_dynamic

void main() {}
'''),
        isTrue,
      );
    });

    test('is justified by a block comment that has the line directly above '
        'to itself', () {
      expect(
        justified('''
/* The caller has already tested the text for null. */
// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isTrue,
      );
    });

    test('is justified by a block comment of several lines that ends on the '
        'line directly above', () {
      expect(
        justified('''
/*
 * The caller has already tested the text for null.
 */
int length(String? text) => text!.length; // ignore: assay/avoid_non_null_assertion
'''),
        isTrue,
      );
    });

    test('is not justified by a block comment that is a documentation '
        'comment, has no text or shares its line with code', () {
      expect(
        justified('''
/** The length of the text, which the caller has tested for null. */
// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
      expect(
        justified('''
/*
 *
 */
// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
      expect(
        justified('''
/* The caller has already tested the text for null. */ var count = 0;
// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
      expect(
        justified('''
var count = 0; /* The caller has already tested the text for null. */
// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
    });

    test('is not justified by a block comment that ends further up', () {
      expect(
        justified('''
/* The caller has already tested the text for null. */

// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
    });

    test('is not justified with nothing above it', () {
      expect(justified('// ignore_for_file: assay/avoid_dynamic\n'), isFalse);
      expect(
        justified('''
int length(String? text) {
  return text!.length; // ignore: assay/avoid_non_null_assertion
}
'''),
        isFalse,
      );
    });

    test('is not justified by a comment further up', () {
      expect(
        justified('''
// The caller has already tested the text for null.

// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
    });

    test('is not justified by a documentation comment', () {
      expect(
        justified('''
/// The length of the text, which the caller has tested for null.
// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
    });

    test('is not justified by a comment that has no text', () {
      expect(
        justified('''
//
// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
    });

    test('is not justified by a comment at the end of a code line', () {
      expect(
        justified('''
var count = 0; // The caller has already tested the text for null.
// ignore: assay/avoid_non_null_assertion
int length(String? text) => text!.length;
'''),
        isFalse,
      );
    });

    test('is not justified by another suppression', () {
      final suppressions = scanSuppressions('''
// The file mirrors a wire format that has no types.
// ignore_for_file: assay/avoid_dynamic
// ignore_for_file: unused_import
''');

      expect(suppressions.map((suppression) => suppression.isJustified), [
        isTrue,
        isFalse,
      ]);
    });
  });

  group('a suppression silences', () {
    final onLine = scanSuppressions('''
var first = 1;
var second = 2; // ignore: assay/avoid_global_mutable_state, unused_import
''').single;
    final forFile = scanSuppressions(
      '// ignore_for_file: assay/avoid_global_mutable_state\n',
    ).single;

    test('a code it names on the line it applies to', () {
      expect(
        onLine.silences('assay/avoid_global_mutable_state', line: 2),
        isTrue,
      );
      expect(onLine.silences('unused_import', line: 2), isTrue);
    });

    test('no other line, and no code it does not name', () {
      expect(
        onLine.silences('assay/avoid_global_mutable_state', line: 1),
        isFalse,
      );
      expect(onLine.silences('avoid_global_mutable_state', line: 2), isFalse);
    });

    test('every line when it is for the whole file', () {
      expect(
        forFile.silences('assay/avoid_global_mutable_state', line: 40),
        isTrue,
      );
      expect(forFile.silences('unused_import', line: 40), isFalse);
    });
  });

  group('a suppression silences a rule of assay', () {
    test('that it names with the prefix or by the name alone, among other '
        'codes, on the line it applies to', () {
      final suppressions = scanSuppressions('''
var first = 1; // ignore: assay/avoid_global_mutable_state
var second = 2; // ignore: unused_import, avoid_global_mutable_state
// ignore: avoid_dynamic, Avoid_Global_Mutable_State
var third = 3;
''');

      expect(
        [
          for (final suppression in suppressions)
            suppression.silencesRule(
              'avoid_global_mutable_state',
              line: suppression.appliesToLine ?? 0,
            ),
        ],
        [isTrue, isTrue, isTrue],
      );
      expect(suppressions[2].appliesToLine, 4);
    });

    test('on no other line, and no rule it does not name', () {
      final suppression = scanSuppressions('''
// ignore: avoid_global_mutable_state
var first = 1;
''').single;

      expect(
        suppression.silencesRule('avoid_global_mutable_state', line: 1),
        isFalse,
      );
      expect(suppression.silencesRule('avoid_dynamic', line: 2), isFalse);
    });

    test('on every line when it is for the whole file, in either '
        'form', () {
      final suppressions = scanSuppressions('''
// ignore_for_file: avoid_dynamic
// ignore_for_file: unused_import, assay/avoid_late
''');

      expect(suppressions[0].silencesRule('avoid_dynamic', line: 40), isTrue);
      expect(suppressions[1].silencesRule('avoid_late', line: 40), isTrue);
      expect(suppressions[1].silencesRule('avoid_dynamic', line: 40), isFalse);
    });

    test('not by a blanket form, nor by the name with the prefix of another '
        'plugin', () {
      final suppressions = scanSuppressions('''
var first = 1; // ignore: type=lint
var second = 2; // ignore: other_plugin/avoid_dynamic
''');

      expect(suppressions[0].silencesRule('avoid_dynamic', line: 1), isFalse);
      expect(suppressions[1].silencesRule('avoid_dynamic', line: 2), isFalse);
    });
  });

  group('the text of a file without its suppressions', () {
    test('has every suppression comment turned into a plain comment, for '
        'one location and for a file', () {
      const source = '''
// A reason.
// ignore_for_file: unused_import, undefined_identifier
import 'dart:io';

int total() {
  // ignore: undefined_function
  return rest() + missing; //ignore: type=lint
}
''';

      final text = withoutSuppressions(source);

      expect(text, '''
// A reason.
// _gnore_for_file: unused_import, undefined_identifier
import 'dart:io';

int total() {
  // _gnore: undefined_function
  return rest() + missing; //_gnore: type=lint
}
''');
      expect(scanSuppressions(text ?? source), isEmpty);
    });

    test('keeps its length and its lines, so that a place in it is the same '
        'place in the file', () {
      const source =
          'int a = missing; // ignore: undefined_identifier\r\n'
          '/// ignore: undefined_identifier\r\n'
          'int b = missing;\r\n';

      final text = withoutSuppressions(source) ?? '';

      expect(text, hasLength(source.length));
      expect(text.indexOf('missing;\r\n'), source.indexOf('missing;\r\n'));
      expect('\n'.allMatches(text), hasLength(3));
    });

    test('has a comment turned that starts as a suppression and names no '
        'code', () {
      expect(
        withoutSuppressions('// ignore: \nint a = 1;\n'),
        '// _gnore: \nint a = 1;\n',
      );
    });

    test('is not there for a file that has no suppression: not for the '
        'word in a string, in code or in the middle of a comment', () {
      expect(withoutSuppressions('int a = 1;\n'), isNull);
      expect(
        withoutSuppressions('''
// We ignore: nothing. See "// ignore: unused_import" in the guide.
/* ignore: unused_import */
const ignore = '// ignore: unused_import';
const text = \'\'\'
// ignore_for_file: unused_import
\'\'\';
'''),
        isNull,
      );
    });
  });
}
