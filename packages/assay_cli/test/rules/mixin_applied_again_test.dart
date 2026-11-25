import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = MixinAppliedAgain();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('mixin_applied_again declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'mixin_applied_again');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the mixin');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('mixin_applied_again reports', () {
    test('a mixin that the superclass applies already, at the mixin, with '
        'the message and the how-to-fix text of the rule', () async {
      const source = '''
mixin Logging {
  void log(String text) => print(text);
}

class Base with Logging {}

class Panel extends Base with Logging {}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'Logging', inside: 'extends Base with Logging'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'a mixin twice in one clause, one applied two levels below, one of '
      'an enum and of a class alias, and one of the same type arguments',
      () async {
        await expectReported(
          '''
mixin Logging {}
mixin Holder<T> {}

class Base with Logging, Holder<int> {}
class Middle extends Base {}
class Top extends Middle with Logging {}
class Same extends Base with Holder<int> {}
class Twice with Logging, Logging {}
enum Side with Logging, Logging { left }
class Alias = Base with Logging;
''',
          [
            ('Logging', 'Middle with Logging'),
            ('Holder<int>', 'Base with Holder<int> {}'),
            ('Logging', 'Logging {}\nenum'),
            ('Logging', 'Logging { left }'),
            ('Logging', 'Base with Logging;'),
          ],
        );
      },
    );
  });

  group('mixin_applied_again is silent for', () {
    test('a mixin applied again over a class between that overrides one of '
        'its members, also the class that applied it first, and over a '
        'mixin between that does', () async {
      await expectReported('''
mixin Logging {
  String who() => 'logging';
}
mixin Loud {
  String who() => 'loud';
}

class Base with Logging {}
class Quiet extends Base {
  @override
  String who() => 'quiet';
}
class Again extends Quiet with Logging {}

class Own with Logging {
  @override
  String who() => 'own';
}
class OwnAgain extends Own with Logging {}

class Mixed with Logging, Loud, Logging {}
''', []);
    });

    test(
      'a mixin with an instance field that has an initializer, a mixin '
      'that the superclass only implements, and a first application',
      () async {
        await expectReported('''
mixin Counting {
  int count = 0;
}
mixin Logging {}

class Base with Counting {}
class Again extends Base with Counting {}

class Implementing implements Logging {}
class Applying extends Implementing with Logging {}
''', []);
      },
    );
  });

  group("the fix of mixin_applied_again in assay's engine", () {
    test('deletes the mixin with its comma, or the whole with clause where '
        'it is the only mixin', () async {
      expect(
        await fixedSource(rule, '''
mixin Logging {}
mixin Sized {}

class Base with Logging {}
class Panel extends Base with Logging {}
class Pair extends Base with Logging, Sized {}
class Last extends Base with Sized, Logging {}
'''),
        '''
mixin Logging {}
mixin Sized {}

class Base with Logging {}
class Panel extends Base {}
class Pair extends Base with Sized {}
class Last extends Base with Sized {}
''',
      );
    });

    test('is not offered for the only mixin of a class alias, nor where a '
        'comment stands in what it deletes', () async {
      const source = '''
mixin Logging {}

class Base with Logging {}
class Alias = Base with Logging;
class Panel extends Base with /* again */ Logging {}
''';
      expect(await violationsOf(rule, source), hasLength(2));
      expect(await fixedSource(rule, source), source);
    });
  });
}
