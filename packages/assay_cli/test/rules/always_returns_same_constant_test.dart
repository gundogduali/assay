import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = AlwaysReturnsSameConstant();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, in source order.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('always_returns_same_constant declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'always_returns_same_constant');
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

  group('always_returns_same_constant reports', () {
    test('conditions whose every return gives the same boolean, at the name, '
        'with the message and the how-to-fix text of the rule', () async {
      const source = '''
bool isValid(String text) {
  if (text.isEmpty) return true;
  if (text.length > 10) return true;
  return true;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'isValid')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('numbers, negative ones among them, strings, nested conditions '
        'and blocks, an if/else chain whose branches differ in their code, '
        'and a getter', () async {
      await expectReported(
        '''
int code(int status) {
  if (status > 0) {
    if (status > 9) return -1;
    return -1;
  }
  return -1;
}

String label(bool short) {
  if (short) {
    return 'ok';
  } else {
    return ('ok');
  }
}

final class Flags {
  Flags(this.on);

  final bool on;

  double get ratio {
    if (on) return 0.5;
    if (on == false) return 0.5;
    return 0.5;
  }
}
''',
        ['code', 'label', 'ratio'],
      );
    });
  });

  group('always_returns_same_constant does not report', () {
    test('returns of different values, a body with another statement, '
        'a single return, and a value that is no literal', () async {
      await expectReported(r'''
bool isValid(String text) {
  if (text.isEmpty) return false;
  return true;
}

bool load(bool cached, void Function() compute) {
  if (cached) return true;
  compute();
  return true;
}

bool always() {
  return true;
}

const limit = 3;

int bound(bool high) {
  if (high) return limit;
  return limit;
}

String named(bool loud, String name) {
  if (loud) return 'hi $name';
  return 'hi $name';
}

int mixed(bool whole) {
  if (whole) return 1;
  return 1.0.toInt();
}
''', []);
    });

    test('null, which always_returns_null judges, an override, a body that '
        'can end without a value, an if/else whose two branches are the '
        'same code and an if whose branch is the return after it, which '
        'no_equal_branches reports', () async {
      await expectReported('''
bool shown(String name) {
  if (name.isEmpty) return true;
  return true;
}

String? pick(bool first) {
  if (first) return null;
  return null;
}

abstract interface class Check {
  bool passes(int value);
}

final class Always implements Check {
  bool passes(int value) {
    if (value > 0) return true;
    return true;
  }
}

int? maybe(bool ready) {
  if (ready) return 1;
  if (!ready) return 1;
}

bool same(bool ready) {
  if (ready) {
    return true;
  } else {
    return true;
  }
}
''', []);
    });
  });
}
