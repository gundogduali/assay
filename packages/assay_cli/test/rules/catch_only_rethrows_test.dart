import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = CatchOnlyRethrows();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('catch_only_rethrows declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'catch_only_rethrows');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the catch clause');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('catch_only_rethrows reports', () {
    test('a catch that only rethrows, at the clause, with the message and '
        'the how-to-fix text of the rule', () async {
      const source = '''
void load() {
  try {
    print('load');
  } catch (error) {
    rethrow;
  }
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'catch (error) {\n    rethrow;\n  }'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the last of several clauses, and one beside a finally', () async {
      await expectReported(
        '''
void load() {
  try {
    print('load');
  } on FormatException {
    print('bad');
  } on StateError catch (error, stack) {
    rethrow;
  }
  try {
    print('again');
  } on Object {
    rethrow;
  } finally {
    print('done');
  }
}
''',
        [
          'on StateError catch (error, stack) {\n    rethrow;\n  }',
          'on Object {\n    rethrow;\n  }',
        ],
      );
    });
  });

  group('catch_only_rethrows is silent for', () {
    test('a clause that only rethrows before another, which keeps that one '
        'from catching the error', () async {
      await expectReported('''
void load() {
  try {
    print('load');
  } on FormatException {
    rethrow;
  } catch (error) {
    print(error);
  }
}
''', []);
    });

    test('a clause that does something before it rethrows, and one that '
        'throws another error', () async {
      await expectReported(r'''
void load() {
  try {
    print('load');
  } catch (error) {
    print(error);
    rethrow;
  }
  try {
    print('again');
  } catch (error) {
    throw StateError('$error');
  }
}
''', []);
    });
  });

  group("the fix of catch_only_rethrows in assay's engine", () {
    test(
      'deletes the clause where another clause or a finally stays',
      () async {
        expect(
          await fixedSource(rule, '''
void load() {
  try {
    print('load');
  } on FormatException {
    print('bad');
  } catch (error) {
    rethrow;
  }
  try {
    print('again');
  } catch (error) {
    rethrow;
  } finally {
    print('done');
  }
}
'''),
          '''
void load() {
  try {
    print('load');
  } on FormatException {
    print('bad');
  }
  try {
    print('again');
  } finally {
    print('done');
  }
}
''',
        );
      },
    );

    test('writes the statements of the body in the place of a try that has '
        'no other clause and no finally', () async {
      expect(
        await fixedSource(rule, '''
Future<void> load() async {
  try {
    // Wait first.
    await Future<void>.delayed(Duration.zero);
    print('load');
  } catch (error) {
    rethrow;
  }
}
'''),
        '''
Future<void> load() async {
  // Wait first.
  await Future<void>.delayed(Duration.zero);
  print('load');
}
''',
      );
    });

    test('is not offered where the body of such a try declares a name or a '
        'comment stands in the clause', () async {
      const source = '''
void load() {
  try {
    final text = 'load';
    print(text);
  } catch (error) {
    rethrow;
  }
  try {
    print('again');
  } catch (error) {
    // Let it through.
    rethrow;
  }
}
''';
      expect(await violationsOf(rule, source), hasLength(2));
      expect(await fixedSource(rule, source), source);
    });
  });
}
