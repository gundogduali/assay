import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  const extensions = FileExtensionListRuleParameter(
    name: 'image_extensions',
    defaultValue: ['png', 'jpg'],
    description: 'The extensions of the files that are images.',
  );
  const schema = RuleParameterSchema([extensions]);

  group('a rule parameter that is a list of file extensions', () {
    test('takes a list of extensions written without the dot, as they are '
        'written, and an empty list', () {
      expect(extensions.parse(['png', 'JPG', 'webp', 'x-icon', 'c++']), [
        'png',
        'JPG',
        'webp',
        'x-icon',
        'c++',
      ]);
      expect(extensions.parse(const <Object?>[]), isEmpty);
    });

    test('takes no list with an entry that is no name of an extension, nor '
        'what is no list', () {
      for (final raw in <Object?>[
        ['.png'],
        ['tar.gz'],
        ['png', ''],
        ['p ng'],
        ['images/png'],
        ['png', 3],
        ['png', null],
        'png',
        {'png': true},
        null,
      ]) {
        expect(extensions.parse(raw), isNull, reason: '$raw');
      }
    });

    test('says in words what kind of value it takes', () {
      expect(
        extensions.valueKind,
        'a list of file extensions without the dot, such as png',
      );
    });

    test('has its default when nothing is chosen, and the chosen value over '
        'it', () {
      expect(RuleParameters(schema).valueOf(extensions), ['png', 'jpg']);
      expect(
        RuleParameters(schema, const {
          'image_extensions': ['svg'],
        }).valueOf(extensions),
        ['svg'],
      );
    });

    test('refuses a value of another kind', () {
      expect(
        () => RuleParameters(schema, const {
          'image_extensions': ['.svg'],
        }),
        throwsArgumentError,
      );
    });
  });

  test('whether a path ends with one of the extensions, compared without '
      'regard to case', () {
    const images = ['png', 'jpeg'];

    expect(FileExtensionListRuleParameter.hasOneOf('a/b.PNG', images), true);
    expect(FileExtensionListRuleParameter.hasOneOf('a/b.png', images), true);
    expect(FileExtensionListRuleParameter.hasOneOf('b.9.png', images), true);
    expect(FileExtensionListRuleParameter.hasOneOf('b.Jpeg', images), true);
    expect(FileExtensionListRuleParameter.hasOneOf('b.jpg', images), false);
    expect(FileExtensionListRuleParameter.hasOneOf('png', images), false);
    expect(FileExtensionListRuleParameter.hasOneOf('a/.png', images), false);
    expect(FileExtensionListRuleParameter.hasOneOf('a.png/b', images), false);
    expect(FileExtensionListRuleParameter.hasOneOf('b.pngx', images), false);
  });
}
