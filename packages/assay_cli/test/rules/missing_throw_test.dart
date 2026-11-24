import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = MissingThrow();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, in source order.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('missing_throw declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'missing_throw');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Throw the created error');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('missing_throw reports', () {
    test('an error created as a statement of its own, at the creation, with '
        'the message and the how-to-fix text of the rule', () async {
      const source = '''
void check(int count) {
  if (count < 0) {
    ArgumentError.value(count, 'count');
  }
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, "ArgumentError.value(count, 'count')"),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test("an Exception, a subclass of the project's own of Error and of "
        'Exception, a const one, and one in a closure', () async {
      await expectReported(
        '''
class Broken extends Error {}

class Refused implements Exception {
  const Refused(this.code);

  final int code;
}

void check(bool ready, List<void Function()> later) {
  if (!ready) Exception('not ready');
  Broken();
  const Refused(1);
  later.add(() {
    StateError('late');
  });
}
''',
        [
          "Exception('not ready')",
          'Broken()',
          'const Refused(1)',
          "StateError('late')",
        ],
      );
    });
  });

  group('missing_throw does not report', () {
    test('a thrown error, an error that is kept, returned or handed on, and '
        'any other object created and dropped', () async {
      await expectReported('''
import 'dart:async';

final errors = <Object>[];

Object check(bool ready) {
  if (!ready) throw StateError('not ready');
  final error = ArgumentError('kept');
  errors.add(FormatException('handed on'));
  Timer(Duration.zero, () {});
  Future<void>.delayed(Duration.zero);
  Object();
  return error;
}

Error make() => UnsupportedError('returned');
''', []);
    });
  });

  group("the fix of missing_throw in assay's engine", () {
    test('throws the created error', () async {
      expect(
        await fixedSource(rule, '''
void check(int count) {
  if (count < 0) {
    RangeError.value(count);
  }
  Exception('done');
}
'''),
        '''
void check(int count) {
  if (count < 0) {
    throw RangeError.value(count);
  }
  throw Exception('done');
}
''',
      );
    });
  });
}
