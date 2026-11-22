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
    });

    test('says in words what kind of value it takes', () {
      expect(allowFinal.valueKind, 'true or false');
      expect(markers.valueKind, 'a list of strings');
      expect(allowed.valueKind, 'a list of numbers');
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
