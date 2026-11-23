import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  const maxKb = ResolutionLimitsRuleParameter(
    name: 'max_kb',
    defaultValue: ResolutionLimits.of([
      (resolution: 1, max: 500),
      (resolution: 2, max: 1000),
      (resolution: 3, max: 1500),
    ]),
    description: 'The largest size of an image, by its resolution.',
  );
  const schema = RuleParameterSchema([maxKb]);

  group('a rule parameter that is a whole number for each resolution', () {
    test('takes a map whose keys are written as the name of a resolution '
        'directory and whose values are whole numbers above zero', () {
      final limits = maxKb.parse({
        '1.0x': 300,
        '2x': 600,
        '1.5x': 450,
        '3.x': 900,
      });

      expect(limits?.toJson(), {
        '1.0x': 300,
        '1.5x': 450,
        '2.0x': 600,
        '3.0x': 900,
      });
    });

    test('takes no map with a key that is no resolution, nor one that names '
        'a resolution twice, nor one with a value that is no whole number '
        'above zero, nor an empty map, nor what is no map', () {
      for (final raw in <Object?>[
        {'2.0': 500},
        {2.0: 500},
        {2: 500},
        {'2.0X': 500},
        {'x': 500},
        {'.5x': 500},
        {'0x': 500},
        {'@2x': 500},
        {'2x': 500, '2.0x': 600},
        {'1.0x': 0},
        {'1.0x': -1},
        {'1.0x': 1.5},
        {'1.0x': '500'},
        {'1.0x': null},
        <Object?, Object?>{},
        500,
        ['1.0x', 500],
        null,
      ]) {
        expect(maxKb.parse(raw), isNull, reason: '$raw');
      }
    });

    test('says in words what kind of value it takes', () {
      expect(
        maxKb.valueKind,
        'a map from a resolution, such as 2.0x, to a whole number above '
        'zero',
      );
    });

    test('has its default when nothing is chosen, and the map it is given '
        'in place of it', () {
      expect(RuleParameters(schema).valueOf(maxKb).toJson(), {
        '1.0x': 500,
        '2.0x': 1000,
        '3.0x': 1500,
      });
      expect(
        RuleParameters(schema, const {
          'max_kb': {'2.0x': 800},
        }).valueOf(maxKb).toJson(),
        {'2.0x': 800},
      );
    });

    test('lays a written map over the one before it, resolution by '
        'resolution: the resolutions it names take its numbers, the others '
        'keep theirs, and one only it names is added', () {
      final written =
          maxKb.parse({'3x': 2000, '4.0x': 2500}) ?? maxKb.defaultValue;

      expect(maxKb.over(maxKb.defaultValue, written).toJson(), {
        '1.0x': 500,
        '2.0x': 1000,
        '3.0x': 2000,
        '4.0x': 2500,
      });
      expect(maxKb.partsOf(written), {'3.0x': 2000, '4.0x': 2500});
    });

    test('is the only kind of rule parameter whose written value is laid '
        'over the one before it; the others take its place as a whole', () {
      const markers = StringListRuleParameter(
        name: 'markers',
        defaultValue: ['TODO'],
        description: 'Markers.',
      );

      expect(markers.over(['TODO'], ['FIXME']), ['FIXME']);
      expect(markers.partsOf(['FIXME']), isNull);
    });

    test('refuses a value of another kind', () {
      expect(
        () => RuleParameters(schema, const {'max_kb': 500}),
        throwsArgumentError,
      );
    });
  });

  group('the whole number for a resolution', () {
    final limits = maxKb.defaultValue;

    test('is the one the map gives for that resolution', () {
      expect(limits.maxFor(1), 500);
      expect(limits.maxFor(2), 1000);
      expect(limits.maxFor(3), 1500);
    });

    test('is that of the nearest lower resolution of the map for a '
        'resolution the map does not hold', () {
      expect(limits.maxFor(1.5), 500);
      expect(limits.maxFor(2.625), 1000);
      expect(limits.maxFor(4), 1500);
    });

    test('is that of the lowest resolution of the map for a resolution '
        'below all of them', () {
      expect(maxKb.parse({'2.0x': 800})?.maxFor(1), 800);
      expect(limits.maxFor(0.75), 500);
    });
  });

  test('a value is written as an options file writes it, and is equal to a '
      'value of the same numbers however its keys are written', () {
    final written = maxKb.parse({'2x': 800, '1x': 400});

    expect(jsonEncode(written), '{"1.0x":400,"2.0x":800}');
    expect(written, maxKb.parse({'1.0x': 400, '2.0x': 800}));
    expect(written, isNot(maxKb.parse({'1.0x': 400, '2.0x': 900})));
    expect(maxKb.parse(written), written);
    expect('$written', '1.0x: 400, 2.0x: 800');
  });
}
