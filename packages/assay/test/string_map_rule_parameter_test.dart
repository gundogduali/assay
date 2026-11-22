import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  const releases = StringMapRuleParameter(
    name: 'releases',
    defaultValue: {},
    description: 'The release method of each type.',
  );
  const schema = RuleParameterSchema([releases]);

  group('a rule parameter that is a map of strings', () {
    test('takes a map whose keys and values are strings', () {
      expect(releases.parse({'Database': 'close', 'Player': 'stop'}), {
        'Database': 'close',
        'Player': 'stop',
      });
      expect(releases.parse(const <String, Object?>{}), isEmpty);
    });

    test('takes no map with a value that is no string, and nothing that is '
        'no map', () {
      expect(releases.parse({'Database': 3}), isNull);
      expect(releases.parse({'Database': null}), isNull);
      expect(
        releases.parse({
          'Database': ['close'],
        }),
        isNull,
      );
      expect(releases.parse({3: 'close'}), isNull);
      expect(releases.parse(['Database', 'close']), isNull);
      expect(releases.parse('Database'), isNull);
      expect(releases.parse(null), isNull);
    });

    test('says in words what kind of value it takes', () {
      expect(releases.valueKind, 'a map of strings');
    });

    test('has its default when nothing is chosen, and the chosen value over '
        'it', () {
      expect(RuleParameters(schema).valueOf(releases), isEmpty);
      expect(
        RuleParameters(schema, const {
          'releases': {'Database': 'close'},
        }).valueOf(releases),
        {'Database': 'close'},
      );
    });

    test('refuses a value of another kind', () {
      expect(
        () => RuleParameters(schema, const {
          'releases': ['Database'],
        }),
        throwsArgumentError,
      );
    });
  });
}
