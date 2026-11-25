import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ConstructorCouldBeConst();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places, {
    bool usesFlutter = false,
  }) async {
    expect(
      await violationsOf(
        rule,
        source,
        placed: Placed(usesFlutter: usesFlutter),
      ),
      [
        for (final (text, inside) in places)
          isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
      ],
    );
  }

  group('constructor_could_be_const declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'with a fix and without rule parameters of its own', () {
      expect(rule.name, 'constructor_could_be_const');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix.description, "Add 'const'");
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('constructor_could_be_const reports', () {
    test('the constructor of a private class with final fields, at its '
        'name, with the message and the how-to-fix text of the rule', () async {
      const source = '''
class _Entry {
  _Entry(this.key, this.value);

  final String key;
  final int value;
}

int read() => _Entry('a', 1).value;
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, '_Entry', inside: '  _Entry('),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a private named constructor of a public class, constant field '
        'initializers, initializers from parameters and constants, a const '
        'super constructor and a redirection to a const one', () async {
      await expectReported(
        '''
class Base {
  const Base(this.id);
  final int id;
}

class Point extends Base {
  Point._origin() : x = 0, y = 0, super(0);
  Point._(int both) : x = both, y = both, super(both);

  final int x;
  final int y;
  final String unit = 'm';
  static int count = 0;
}

class _Pair {
  const _Pair(this.first, this.second);
  _Pair.same(int value) : this(value, value);

  final int first;
  final int second;
}

int read() => Point._origin().x + Point._(1).y + _Pair.same(2).first;
''',
        [
          ('Point._origin', 'Point._origin()'),
          ('Point._', 'Point._(int'),
          ('_Pair.same', '_Pair.same(int'),
        ],
      );
    });
  });

  group('constructor_could_be_const is silent for', () {
    test('a constructor that no call in the file gives constants only, '
        'since const would change none of them, and one that nothing '
        'calls', () async {
      await expectReported('''
class _Holder {
  _Holder(this.items);
  final List<int> items;
}

class _Unused {
  _Unused(this.size);
  final int size;
}

_Holder make(List<int> items) => _Holder(items);

_Holder fresh() => _Holder([1]);
''', []);
    });

    test('a constructor that code outside the library can call: public, of '
        'a public class', () async {
      await expectReported('''
class Point {
  Point(this.x, this.y);
  Point.origin() : x = 0, y = 0;

  final int x;
  final int y;
}
''', []);
    });

    test('a mutable or late field, an initializer that is no constant, a '
        'body, an assert, a factory, a constructor that is const, and the one '
        'of a holder of static members that forbids instances', () async {
      await expectReported('''
class _Counter {
  _Counter(this.count);
  int count;
}

class _Lazy {
  _Lazy();
  late final int value = 1;
}

class _Stamp {
  _Stamp();
  final DateTime at = DateTime.now();
  final List<int> sizes = [];
}

class _Doubled {
  _Doubled(int value) : twice = value * 2;
  final int twice;
}

class _Logged {
  _Logged(this.name) {
    print(name);
  }
  final String name;
}

class _Checked {
  _Checked(this.size) : assert(size > 0);
  final int size;
}

class _Made {
  factory _Made() => const _Made._();
  const _Made._();
}

class Keys {
  Keys._();

  static const first = 'a';
  static String second() => 'b';
}

void use() => print([
  _Counter(1),
  _Lazy(),
  _Stamp(),
  _Doubled(1),
  _Logged('a'),
  _Checked(1),
  _Made(),
]);
''', []);
    });

    test(
      'a superclass without a const constructor and a mixin with a field',
      () async {
        await expectReported(
          '''
class Base {
  Base();
}

mixin Tagged {
  String tag = 'none';
}

mixin Named {
  String get name => 'n';
}

class _FromBase extends Base {
  _FromBase(this.size);
  final int size;
}

class _WithTag with Tagged {
  _WithTag(this.size);
  final int size;
}

class _WithName with Named {
  _WithName(this.size);
  final int size;
}

void use() => print([_FromBase(1), _WithTag(1), _WithName(1)]);
''',
          [('_WithName', '  _WithName(this')],
        );
      },
    );

    test('a class that is immutable or extends one, a widget among them, '
        'which the lint of the SDK asks the same of', () async {
      await expectReported(
        '''
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

@immutable
class Value {
  const Value();
}

class _Wrapped extends Value {
  _Wrapped(this.size);
  final int size;
}

@immutable
class _Marked {
  _Marked(this.size);
  final int size;
}

class _Label extends StatelessWidget {
  _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text);
}

void use() => print([_Wrapped(1), _Marked(1), _Label('a')]);
''',
        [],
        usesFlutter: true,
      );
    });
  });

  group("the fix of constructor_could_be_const in assay's engine", () {
    test('writes const before the constructor, after its comment and its '
        'annotations', () async {
      expect(
        await fixedSource(rule, '''
class _Entry {
  /// Creates the entry.
  @Deprecated('use another')
  _Entry(this.key);

  final String key;
}

String read() => _Entry('a').key;
'''),
        '''
class _Entry {
  /// Creates the entry.
  @Deprecated('use another')
  const _Entry(this.key);

  final String key;
}

String read() => _Entry('a').key;
''',
      );
    });
  });
}
