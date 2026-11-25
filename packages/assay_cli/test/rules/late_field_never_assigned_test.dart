import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = LateFieldNeverAssigned();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places, {
    Placed placed = const Placed(),
  }) async {
    expect(await violationsOf(rule, source, placed: placed), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('late_field_never_assigned declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'late_field_never_assigned');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('that it takes over the violations of avoid_late, which reports '
        'the same field at the same place', () {
      expect(rule.takesOver, {'avoid_late'});
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('late_field_never_assigned reports', () {
    test(
      'a private late field that is read and that nothing assigns, at '
      'its name, with the message and the how-to-fix text of the rule',
      () async {
        const source = '''
class Box {
  late int _value;

  int get value => _value;
}
''';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(
            rule.name,
            rangeOfText(source, '_value', inside: 'int _value'),
          ),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a late final field, a static one, a top-level one, and one read in '
        'another file of the library', () async {
      await expectReported(
        '''
part 'other.dart';

late final String _name;

class Box {
  late final int _size;
  static late int _count;

  int get size => _size + _count + _name.length;
}

class Shelf {
  late int _width;
}
''',
        [
          ('_name', 'String _name'),
          ('_size', 'int _size'),
          ('_count', 'int _count'),
          ('_width', 'int _width'),
        ],
        placed: const Placed(
          beside: {
            'lib/other.dart': '''
part of 'source.dart';

int widthOf(Shelf shelf) => shelf._width;
''',
          },
        ),
      );
    });
  });

  group('late_field_never_assigned is silent for', () {
    test('a field with an initializer, one assigned in the class, by a '
        'constructor or in another file of the library, and a public '
        'one', () async {
      await expectReported(
        '''
part 'other.dart';

class Box {
  Box(this._given) : _initialized = 1;

  late int _withValue = 2;
  late int _assigned;
  late final int _given;
  late final int _initialized;
  late int _elsewhere;
  late int open;

  void set() => _assigned = 3;

  int get all =>
      _withValue + _assigned + _given + _initialized + _elsewhere + open;
}
''',
        [],
        placed: const Placed(
          beside: {
            'lib/other.dart': '''
part of 'source.dart';

void fill(Box box) => box._elsewhere = 4;
''',
          },
        ),
      );
    });

    test('a field that is not read, a field of a class with noSuchMethod, '
        'and a late local', () async {
      await expectReported('''
class Unread {
  late int _unread;
}

class Forwarding {
  late int _forwarded;

  int get value => _forwarded;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

int local() {
  late int value;
  value = 1;
  return value;
}
''', []);
    });
  });
}
