import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  const markers = StringListRuleParameter(
    name: 'markers',
    defaultValue: ['TODO'],
    description: 'The marker words.',
  );
  const allowFinal = BoolRuleParameter(
    name: 'allow_final',
    defaultValue: false,
    description: 'Whether a final variable is allowed.',
  );
  const allowed = NumberListRuleParameter(
    name: 'allowed',
    defaultValue: [0, 1],
    description: 'The numbers that are allowed.',
  );
  const max = LimitRuleParameter(
    name: 'max',
    description: 'The largest value a function may have.',
  );
  const schema = RuleParameterSchema([markers, allowFinal]);

  group('a rule parameter schema', () {
    test('holds the two common rule parameters when a rule adds none', () {
      const empty = RuleParameterSchema();

      expect(empty.parameters.map((parameter) => parameter.name), [
        'enabled',
        'exclude',
      ]);
    });

    test("holds the two common rule parameters before the rule's own", () {
      expect(schema.parameters.map((parameter) => parameter.name), [
        'enabled',
        'exclude',
        'markers',
        'allow_final',
      ]);
    });

    test('finds a rule parameter by its name', () {
      expect(schema.find('markers'), same(markers));
      expect(schema.find('exclude'), same(RuleParameterSchema.exclude));
    });

    test('finds nothing for a name the rule does not have', () {
      expect(schema.find('max'), isNull);
    });
  });

  group('a rule parameter', () {
    test('takes a value of its own kind', () {
      expect(allowFinal.parse(true), isTrue);
      expect(markers.parse(['FIXME', 'HACK']), ['FIXME', 'HACK']);
      expect(allowed.parse([-1, 0.5, 100]), [-1, 0.5, 100]);
      expect(allowed.parse(const <Object?>[]), isEmpty);
      expect(max.parse(60), const Limit(60));
      expect(max.parse(0), const Limit(0));
    });

    test('takes no value of another kind', () {
      expect(allowFinal.parse('true'), isNull);
      expect(allowFinal.parse(null), isNull);
      expect(markers.parse('FIXME'), isNull);
      expect(markers.parse(['FIXME', 3]), isNull);
      expect(allowed.parse(3), isNull);
      expect(allowed.parse([1, '2']), isNull);
      expect(allowed.parse([1, true]), isNull);
      expect(allowed.parse([1, null]), isNull);
      expect(max.parse('60'), isNull);
      expect(max.parse(60.0), isNull);
      expect(max.parse(2.5), isNull);
      expect(max.parse(-1), isNull);
      expect(max.parse([60]), isNull);
      expect(max.parse(null), isNull);
    });

    test('says in words what kind of value it takes', () {
      expect(allowFinal.valueKind, 'true or false');
      expect(markers.valueKind, 'a list of strings');
      expect(allowed.valueKind, 'a list of numbers');
      expect(max.valueKind, 'a whole number, zero or more');
    });
  });

  group('a rule parameter that is a limit', () {
    test('has no limit as its default: the rule itself gives none', () {
      expect(max.defaultValue, const Limit.none());
      expect(max.defaultValue.max, isNull);
    });

    test('takes its own value again, as rule parameters hold it', () {
      expect(max.parse(const Limit(60)), const Limit(60));
      expect(max.parse(const Limit.none()), const Limit.none());
    });
  });

  group('a rule parameter that is a whole number with a minimum', () {
    const tokens = WholeNumberRuleParameter(
      name: 'min_tokens',
      defaultValue: 100,
      minimum: 20,
      description: 'The fewest tokens a block has.',
    );
    const lines = WholeNumberRuleParameter(
      name: 'min_lines',
      defaultValue: 10,
      minimum: 1,
      description: 'The fewest lines a copy spans.',
    );

    test('takes a whole number at its minimum or over it', () {
      expect(tokens.parse(20), 20);
      expect(tokens.parse(100), 100);
      expect(lines.parse(1), 1);
    });

    test('takes no whole number under its minimum, and no number that is '
        'not whole', () {
      for (final raw in <Object?>[19, 10, 0, -1, 20.0, 25.5, '20', null]) {
        expect(tokens.parse(raw), isNull, reason: '$raw');
      }
      expect(lines.parse(0), isNull);
    });

    test('says its minimum in words', () {
      expect(tokens.valueKind, 'a whole number, 20 or more');
      expect(lines.valueKind, 'a whole number, 1 or more');
    });

    test('has the minimum 0 unless given one', () {
      const any = WholeNumberRuleParameter(
        name: 'any',
        defaultValue: 0,
        description: 'Any count.',
      );

      expect(any.minimum, 0);
      expect(any.parse(0), 0);
      expect(any.valueKind, 'a whole number, zero or more');
    });
  });

  group('a limit', () {
    test('is passed by a value over it, and by no value at it or under '
        'it', () {
      const limit = Limit(60);

      expect(limit.isPassedBy(61), isTrue);
      expect(limit.isPassedBy(60), isFalse);
      expect(limit.isPassedBy(59), isFalse);
    });

    test('that is none is passed by no value', () {
      expect(const Limit.none().isPassedBy(1 << 40), isFalse);
    });

    test('equals a limit of the same number', () {
      final sixty = Limit(int.parse('60'));

      expect(sixty, const Limit(60));
      expect(sixty.hashCode, const Limit(60).hashCode);
      expect(sixty, isNot(const Limit(61)));
      expect(sixty, isNot(const Limit.none()));
    });

    test('is written as its number, and as null when it is none', () {
      expect(jsonEncode({'max': const Limit(60)}), '{"max":60}');
      expect(jsonEncode({'max': const Limit.none()}), '{"max":null}');
    });
  });

  group('rule parameters', () {
    test('have their defaults when nothing is chosen', () {
      final parameters = RuleParameters(schema);

      expect(parameters.enabled, isTrue);
      expect(parameters.exclude, isEmpty);
      expect(parameters.valueOf(markers), ['TODO']);
      expect(parameters.valueOf(allowFinal), isFalse);
    });

    test('have the chosen values over the defaults', () {
      final parameters = RuleParameters(schema, const {
        'enabled': false,
        'exclude': ['lib/legacy/**'],
        'markers': ['FIXME'],
      });

      expect(parameters.enabled, isFalse);
      expect(parameters.exclude, ['lib/legacy/**']);
      expect(parameters.valueOf(markers), ['FIXME']);
      expect(parameters.valueOf(allowFinal), isFalse);
    });

    test('hold a list of numbers as it was chosen', () {
      const numbers = RuleParameterSchema([allowed]);

      expect(RuleParameters(numbers).valueOf(allowed), [0, 1]);
      expect(
        RuleParameters(numbers, const {
          'allowed': [-1, 0.5, 100],
        }).valueOf(allowed),
        [-1, 0.5, 100],
      );
    });

    test('hold no limit until one is chosen, and then the chosen one', () {
      const limited = RuleParameterSchema([max]);

      expect(RuleParameters(limited).valueOf(max), const Limit.none());
      expect(
        RuleParameters(limited, const {'max': 60}).valueOf(max),
        const Limit(60),
      );
    });

    test('refuse a name the schema does not have', () {
      expect(
        () => RuleParameters(schema, const {'max': 3}),
        throwsArgumentError,
      );
    });

    test('refuse a value of the wrong kind', () {
      expect(
        () => RuleParameters(schema, const {'allow_final': 'yes'}),
        throwsArgumentError,
      );
    });

    test('refuse to answer for a rule parameter of another schema', () {
      final parameters = RuleParameters(const RuleParameterSchema());

      expect(() => parameters.valueOf(markers), throwsArgumentError);
    });
  });
}
