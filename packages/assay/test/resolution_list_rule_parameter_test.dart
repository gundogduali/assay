import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  const variants = ResolutionListRuleParameter(
    name: 'variants',
    defaultValue: ['2.0x', '3.0x'],
    description: 'The resolution variants an image is asked to have.',
  );

  group('a rule parameter that is a list of resolutions', () {
    test('takes a list of resolutions written as the name of a resolution '
        'directory, each held as 2.0x, the lowest first', () {
      expect(variants.parse(['3x', '1.5x', '4.x']), ['1.5x', '3.0x', '4.0x']);
      expect(variants.parse(['2.0x']), ['2.0x']);
      expect(variants.parse(<Object?>[]), isEmpty);
    });

    test('takes no entry that is no resolution above zero, no resolution '
        'named twice, and nothing that is no list', () {
      for (final raw in <Object?>[
        '2x',
        ['2.0'],
        ['2.0X'],
        ['@2x'],
        ['0x'],
        [2],
        [2.0],
        ['2x', '2.0x'],
        null,
        {'2x': true},
      ]) {
        expect(variants.parse(raw), isNull, reason: '$raw');
      }
    });

    test('says in words what kind of value it takes', () {
      expect(variants.valueKind, 'a list of resolutions, such as [2.0x, 3.0x]');
    });

    test('takes the place of the value before it as a whole', () {
      expect(variants.over(['2.0x', '3.0x'], ['4.0x']), ['4.0x']);
      expect(variants.partsOf(['4.0x']), isNull);
    });
  });
}
