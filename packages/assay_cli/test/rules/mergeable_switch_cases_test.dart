import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = MergeableSwitchCases();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('mergeable_switch_cases declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, without a fix and without rule parameters of its own', () {
      expect(rule.name, 'mergeable_switch_cases');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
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

  group('mergeable_switch_cases reports', () {
    test(
      'a case of a statement whose body is that of the case before it, at '
      'its head, with the message and the how-to-fix text of the rule',
      () async {
        const source = '''
enum Size { small, medium, large }

void lay(Size size, List<int> child) {
  switch (size) {
    case Size.small:
      child.add(1);
    case Size.medium:
      child.add(1);
    case Size.large:
      child.add(2);
  }
}
''';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(rule.name, rangeOfText(source, 'case Size.medium:')),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test(
      'a case of an expression, cases of constants with others between, '
      'a default last, and a case beside cases that share a body already',
      () async {
        await expectReported(
          '''
int code(int value, List<int> log) {
  switch (value) {
    case 1:
    case 2:
      log.add(value);
    case 3:
      log.clear();
    case 4:
      log.add(value);
    default:
      log.add(value);
  }
  return switch (value) {
    1 => value * 2,
    2 => value + 1,
    3 => value * 2,
    _ => value * 2,
  };
}
''',
          [
            ('case 4:', 'case 4:'),
            ('default:', 'default:'),
            ('3', '3 => value * 2'),
            ('_', '_ => value * 2'),
          ],
        );
      },
    );

    test('adjacent cases that match types, and cases of a statement with a '
        'when clause', () async {
      await expectReported(
        '''
void handle(Object value, bool ready, List<Object> log) {
  switch (value) {
    case int() when ready:
      log.add(0);
    case num():
      log.add(0);
    case String():
      log.clear();
  }
}
''',
        [('case num():', 'case num():')],
      );
    });
  });

  group('mergeable_switch_cases is silent for', () {
    test('cases of the same body with a case between that matches more than '
        'constants, and a default that is not last', () async {
      await expectReported('''
void handle(Object value, List<Object> log) {
  switch (value) {
    case 1:
      log.add(0);
    case int():
      log.clear();
    case 2:
      log.add(0);
  }
}
''', []);
    });

    test('bodies that only leave or only name or build a value, which read '
        'as a table', () async {
      await expectReported('''
enum Size { small, medium, large }

class Theme {
  const Theme(this.primary);
  final int primary;
}

Object? pick(Size size, Theme theme, int width) {
  switch (size) {
    case Size.small:
      break;
    case Size.medium:
      break;
    case Size.large:
      return null;
  }
  final a = switch (size) {
    Size.small => -1,
    Size.medium => -1,
    Size.large => 0,
  };
  final b = switch (size) {
    Size.small => theme.primary,
    Size.medium => theme.primary,
    Size.large => width,
  };
  final c = switch (size) {
    Size.small => const Theme(1),
    Size.medium => const Theme(1),
    Size.large => const Theme(2),
  };
  return [a, b, c];
}
''', []);
    });

    test('bodies that read a member the pattern of each case made '
        'reachable, which the merged case would not reach', () async {
      await expectReported('''
sealed class Outcome {}

class Failure extends Outcome {
  Failure(this.error);
  final String error;
}

class Timeout extends Outcome {
  Timeout(this.error);
  final String error;
}

void show(Outcome state, List<String> log) {
  switch (state) {
    case Failure():
      log.add(state.error);
    case Timeout():
      log.add(state.error);
  }
}
''', []);
    });

    test('a case with a comment, a pattern that declares a variable, a '
        'labelled case, and an expression case with a when clause', () async {
      await expectReported('''
int code(Object value, bool ready, List<Object> log) {
  switch (value) {
    case 1:
      log.add(value);
    case 2:
      // Kept apart: two is retired soon.
      log.add(value);
    case final int number:
      log.add(number);
    case final String text:
      log.add(text);
  }
  switch (value) {
    case 3:
      log.clear();
    again:
    case 4:
      log.clear();
  }
  return switch (value) {
    1 => log.length,
    2 when ready => log.length,
    _ => 0,
  };
}
''', []);
    });
  });
}
