import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = CastToExtensionType();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'cast_to_extension_type',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('cast_to_extension_type declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'cast_to_extension_type');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Call the extension type's constructor");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('cast_to_extension_type reports', () {
    test('a cast of an int to an extension type over int, with the message '
        'and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
extension type Meters(int value) {}

Meters run(int length) => length as Meters;
''');

      expect(violations, [reportedAt(3, 27, 'length as Meters')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a cast of dynamic, of an object, of another extension type and to '
        'a nullable extension type', () async {
      final violations = await violationsOf(rule, '''
extension type Meters(int value) {}

extension type Feet(int value) {}

void run(dynamic raw, Object value, Feet feet) {
  print(raw as Meters);
  print(value as Meters?);
  print(feet as Meters);
}
''');

      expect(violations, [
        reportedAt(6, 9, 'raw as Meters'),
        reportedAt(7, 9, 'value as Meters?'),
        reportedAt(8, 9, 'feet as Meters'),
      ]);
    });
  });

  group('cast_to_extension_type does not report', () {
    test('a cast from an extension type to another type, and a value that '
        'has the extension type already', () async {
      final violations = await violationsOf(rule, '''
extension type Meters(int value) implements int {}

void run(Meters meters, Meters? maybe) {
  print(meters as int);
  print(meters as Object);
  print(meters as Meters);
  print(maybe as Meters?);
}
''');

      expect(violations, isEmpty);
    });
  });

  group("cast_to_extension_type, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
extension type Meters(int value) {}

void run(int length) {
  // Every length of this sensor is in meters already.
  // ignore: cast_to_extension_type
  print(length as Meters);
  print(length as Meters);
}
''');

      expect(violations, [reportedAt(7, 9, 'length as Meters')]);
    });
  });

  group("the fix of cast_to_extension_type in assay's engine", () {
    test('writes a call of the representation constructor, unnamed, named '
        'or private to the library, and of a generic extension type', () async {
      expect(
        await fixedSource(rule, '''
extension type Meters(int value) {}

extension type Feet.of(int value) {}

extension type Grams._(int value) {}

extension type Box<T>(List<T> items) {}

void run(int length, List<String> names) {
  print(length as Meters);
  print(length as Feet);
  print(length as Grams);
  print(names as Box<String>);
}
'''),
        '''
extension type Meters(int value) {}

extension type Feet.of(int value) {}

extension type Grams._(int value) {}

extension type Box<T>(List<T> items) {}

void run(int length, List<String> names) {
  print(Meters(length));
  print(Feet.of(length));
  print(Grams._(length));
  print(Box<String>(names));
}
''',
      );
    });

    test('is not offered where the call would not compile: for a nullable '
        'extension type, a value of another type than the representation, '
        'or a representation that is an extension type', () async {
      const source = '''
extension type Meters(int value) {}

extension type Length(Meters meters) {}

void run(int length, Object value, Meters meters) {
  print(length as Meters?);
  print(value as Meters);
  print(meters as Length);
}
''';

      expect(await fixedSource(rule, source), source);
    });
  });
}
