import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  const most = CeilingRuleParameter(
    name: 'most',
    description: 'The largest share of the lines that are duplicated.',
  );

  group('a rule parameter that is a ceiling', () {
    test('has no ceiling as its default', () {
      expect(most.defaultValue, const Ceiling.none());
      expect(most.defaultValue.most, isNull);
    });

    test('takes a number from 0 to 100, whole or not, and the two ends', () {
      expect(most.parse(3), const Ceiling(3));
      expect(most.parse(4.5), const Ceiling(4.5));
      expect(most.parse(0), const Ceiling(0));
      expect(most.parse(100), const Ceiling(100));
      expect(most.parse(100.0), const Ceiling(100));
    });

    test('takes its own value again, as rule parameters hold it', () {
      expect(most.parse(const Ceiling(3)), const Ceiling(3));
      expect(most.parse(const Ceiling.none()), const Ceiling.none());
    });

    test('takes no number over 100 or under 0, no number that is none, no '
        'threshold and no value of another kind', () {
      for (final raw in <Object?>[
        100.1,
        101,
        -1,
        -0.5,
        double.nan,
        double.infinity,
        double.negativeInfinity,
        const Threshold(3),
        '3',
        '3%',
        true,
        [3],
        {'most': 3},
        null,
      ]) {
        expect(most.parse(raw), isNull, reason: '$raw');
      }
    });

    test('says in words what kind of value it takes', () {
      expect(most.valueKind, 'a number from 0 to 100');
    });

    test('is held by rule parameters, as none until one is chosen', () {
      const schema = RuleParameterSchema([most]);

      expect(RuleParameters(schema).valueOf(most), const Ceiling.none());
      expect(
        RuleParameters(schema, const {'most': 4.5}).valueOf(most),
        const Ceiling(4.5),
      );
      expect(
        () => RuleParameters(schema, const {'most': 120}),
        throwsArgumentError,
      );
    });
  });

  group('a ceiling', () {
    test('equals a ceiling of the same number, whole or not, and no '
        'threshold of it', () {
      final three = Ceiling(num.parse('3'));

      expect(three, const Ceiling(3));
      expect(three, const Ceiling(3.0));
      expect(three.hashCode, const Ceiling(3.0).hashCode);
      expect(three, isNot(const Ceiling(3.5)));
      expect(three, isNot(const Ceiling.none()));
      expect(three, isNot(const Threshold(3)));
      expect(const Ceiling.none(), isNot(const Threshold.none()));
    });

    test('is written as its number, and as null when it is none', () {
      expect(jsonEncode({'most': const Ceiling(3)}), '{"most":3}');
      expect(jsonEncode({'most': const Ceiling(4.5)}), '{"most":4.5}');
      expect(jsonEncode({'most': const Ceiling.none()}), '{"most":null}');
    });

    test('says that it is none in words', () {
      expect('${const Ceiling(3)}', '3');
      expect('${const Ceiling.none()}', 'no ceiling');
    });
  });
}
