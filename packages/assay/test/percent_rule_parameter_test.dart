import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  const least = PercentRuleParameter(
    name: 'least',
    description: 'The least share of the lines that tests cover.',
  );
  const small = WholeNumberRuleParameter(
    name: 'small',
    defaultValue: 20,
    description: 'The fewest lines that count.',
  );

  group('a rule parameter that is a percent', () {
    test('has no threshold as its default', () {
      expect(least.defaultValue, const Threshold.none());
      expect(least.defaultValue.least, isNull);
    });

    test('takes a number from 0 to 100, whole or not, and the two ends', () {
      expect(least.parse(80), const Threshold(80));
      expect(least.parse(72.5), const Threshold(72.5));
      expect(least.parse(0), const Threshold(0));
      expect(least.parse(100), const Threshold(100));
      expect(least.parse(100.0), const Threshold(100));
    });

    test('takes its own value again, as rule parameters hold it', () {
      expect(least.parse(const Threshold(80)), const Threshold(80));
      expect(least.parse(const Threshold.none()), const Threshold.none());
    });

    test('takes no number over 100 or under 0, no number that is none, and '
        'no value of another kind', () {
      for (final raw in <Object?>[
        100.1,
        101,
        -1,
        -0.5,
        double.nan,
        double.infinity,
        double.negativeInfinity,
        '80',
        '80%',
        true,
        [80],
        {'least': 80},
        null,
      ]) {
        expect(least.parse(raw), isNull, reason: '$raw');
      }
    });

    test('says in words what kind of value it takes', () {
      expect(least.valueKind, 'a number from 0 to 100');
    });

    test('is held by rule parameters, as none until one is chosen', () {
      const schema = RuleParameterSchema([least]);

      expect(RuleParameters(schema).valueOf(least), const Threshold.none());
      expect(
        RuleParameters(schema, const {'least': 75.5}).valueOf(least),
        const Threshold(75.5),
      );
      expect(
        () => RuleParameters(schema, const {'least': 120}),
        throwsArgumentError,
      );
    });
  });

  group('a threshold', () {
    test('equals a threshold of the same number, whole or not', () {
      final eighty = Threshold(num.parse('80'));

      expect(eighty, const Threshold(80));
      expect(eighty, const Threshold(80.0));
      expect(eighty.hashCode, const Threshold(80.0).hashCode);
      expect(eighty, isNot(const Threshold(80.5)));
      expect(eighty, isNot(const Threshold.none()));
    });

    test('is written as its number, and as null when it is none', () {
      expect(jsonEncode({'least': const Threshold(80)}), '{"least":80}');
      expect(jsonEncode({'least': const Threshold(72.5)}), '{"least":72.5}');
      expect(jsonEncode({'least': const Threshold.none()}), '{"least":null}');
    });

    test('says that it is none in words', () {
      expect('${const Threshold(80)}', '80');
      expect('${const Threshold.none()}', 'no threshold');
    });
  });

  group('a rule parameter that is a whole number', () {
    test('has the default it was given', () {
      expect(small.defaultValue, 20);
    });

    test('takes a whole number, zero or more', () {
      expect(small.parse(0), 0);
      expect(small.parse(5), 5);
      expect(small.parse(1 << 40), 1 << 40);
    });

    test('takes no negative number, no number that is not whole, and no '
        'value of another kind', () {
      for (final raw in <Object?>[
        -1,
        2.5,
        20.0,
        '20',
        true,
        [20],
        null,
      ]) {
        expect(small.parse(raw), isNull, reason: '$raw');
      }
    });

    test('says in words what kind of value it takes', () {
      expect(small.valueKind, 'a whole number, zero or more');
    });
  });
}
