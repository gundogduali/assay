import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// An enum of three values, for the sources of the tests.
const _mode = '''
enum Mode { dark, light, system }
''';

void main() {
  const rule = EnumComparedInIfChain();

  /// Asserts that the rule reports [source], after the enum, exactly at
  /// [places], each a text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    final text = '$_mode$source';
    expect(await violationsOf(rule, text), [
      for (final (place, inside) in places)
        isViolationOf(rule.name, rangeOfText(text, place, inside: inside)),
    ]);
  }

  group('enum_compared_in_if_chain declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'enum_compared_in_if_chain');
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

  group('enum_compared_in_if_chain reports', () {
    test('an if and an else if that compare a parameter with values of its '
        'enum, from if to the bracket of the condition, with the message and '
        'the how-to-fix text of the rule', () async {
      const source =
          '''
$_mode
int brightness(Mode mode) {
  if (mode == Mode.dark) {
    return 0;
  } else if (mode == Mode.light) {
    return 1;
  }
  return 2;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'if (mode == Mode.dark)')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the value on the right, comparisons joined by ||, a final else, '
        'a nullable value, dot shorthands and a final field', () async {
      await expectReported(
        '''
class Theme {
  Theme(this.mode);

  final Mode mode;

  String name(Mode? chosen) {
    if (Mode.dark == chosen || chosen == Mode.system) {
      return 'dark';
    } else if (chosen == .light) {
      return 'light';
    } else {
      return 'none';
    }
  }

  int level() {
    if (mode == Mode.dark) return 0;
    else if (mode == Mode.light) return 1;
    else if (mode == Mode.system) return 2;
    return 3;
  }
}
''',
        [
          (
            'if (Mode.dark == chosen || chosen == Mode.system)',
            'if (Mode.dark == chosen || chosen == Mode.system)',
          ),
          ('if (mode == Mode.dark)', 'if (mode == Mode.dark) return 0'),
        ],
      );
    });
  });

  group('enum_compared_in_if_chain is silent for', () {
    test('an if alone, a chain that tests something else in one condition, '
        'and a chain that compares two values', () async {
      await expectReported('''
int brightness(Mode mode, Mode other, bool high) {
  if (mode == Mode.dark) return 0;
  if (mode == Mode.dark) {
    return 1;
  } else if (high) {
    return 2;
  }
  if (mode == Mode.dark) {
    return 3;
  } else if (other == Mode.light) {
    return 4;
  }
  return 5;
}
''', []);
    });

    test('a value read through a getter or a call, an if-case, and a chain '
        'that is the else of an if that tests something else', () async {
      await expectReported('''
class Settings {
  Mode get mode => Mode.dark;
  Mode next() => Mode.light;
}

int brightness(Settings settings, Mode mode, bool high) {
  if (settings.mode == Mode.dark) {
    return 0;
  } else if (settings.mode == Mode.light) {
    return 1;
  }
  if (settings.next() == Mode.dark) {
    return 2;
  } else if (settings.next() == Mode.light) {
    return 3;
  }
  if (mode case Mode.dark) {
    return 4;
  } else if (mode == Mode.light) {
    return 5;
  }
  if (high) {
    return 6;
  } else if (mode == Mode.dark) {
    return 7;
  } else if (mode == Mode.light) {
    return 8;
  }
  return 9;
}
''', []);
    });

    test('a comparison that is not one with ==, and values of a class that '
        'is no enum', () async {
      await expectReported('''
class Level {
  const Level(this.value);
  final int value;
  static const low = Level(0);
  static const high = Level(1);
}

int brightness(Mode mode, Level level) {
  if (mode != Mode.dark) {
    return 0;
  } else if (mode != Mode.light) {
    return 1;
  }
  if (level == Level.low) {
    return 2;
  } else if (level == Level.high) {
    return 3;
  }
  return 4;
}
''', []);
    });
  });
}
