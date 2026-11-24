import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = ThrownObjectWithoutToString();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'thrown_object_without_to_string',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('thrown_object_without_to_string declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'thrown_object_without_to_string');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('thrown_object_without_to_string reports', () {
    test('a thrown exception whose class declares no toString, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
class PaymentFailed implements Exception {
  PaymentFailed(this.code);

  final int code;
}

void pay(int code) => throw PaymentFailed(code);
''');

      expect(violations, [reportedAt(7, 29, 'PaymentFailed(code)')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a thrown error, a const one, one in brackets, and a thrown object '
        'of a plain class', () async {
      final violations = await violationsOf(rule, '''
class Broken extends Error {}

class Missing implements Exception {
  const Missing();
}

class Plain {}

void run(int step) {
  if (step == 0) throw Broken();
  if (step == 1) throw const Missing();
  if (step == 2) throw (Plain());
}
''');

      expect(violations, [
        reportedAt(10, 24, 'Broken()'),
        reportedAt(11, 24, 'const Missing()'),
        reportedAt(12, 25, 'Plain()'),
      ]);
    });
  });

  group('thrown_object_without_to_string does not report', () {
    test('a class with a toString of its own or of a class above it, the '
        "SDK's own exceptions and errors, a factory constructor, and a thrown "
        'value that is not created there', () async {
      final violations = await violationsOf(rule, '''
class Failed implements Exception {
  @override
  String toString() => 'Failed';
}

class Worse extends Failed {}

class Made implements Exception {
  Made._();

  factory Made() = _Made;
}

class _Made extends Made {
  _Made() : super._();

  @override
  String toString() => 'Made';
}

void run(int step, Exception caught) {
  if (step == 0) throw Failed();
  if (step == 1) throw Worse();
  if (step == 2) throw Exception('bad');
  if (step == 3) throw StateError('bad');
  if (step == 4) throw FormatException('bad');
  if (step == 5) throw Made();
  throw caught;
}
''');

      expect(violations, isEmpty);
    });
  });

  group("thrown_object_without_to_string, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
class Stop implements Exception {}

void run(bool early) {
  // Only the type of this one is ever tested.
  // ignore: thrown_object_without_to_string
  if (early) throw Stop();
  throw Stop();
}
''');

      expect(violations, [reportedAt(7, 9, 'Stop()')]);
    });
  });
}
