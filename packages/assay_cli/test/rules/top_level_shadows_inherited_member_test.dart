import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = TopLevelShadowsInheritedMember();

  /// Asserts that the rule reports [source] exactly at each name of
  /// [names], the first appearance of it inside the first appearance of
  /// the text it is paired with.
  Future<void> expectReported(
    String source,
    List<(String, String)> names, {
    Placed placed = const Placed(),
  }) async {
    expect(await violationsOf(rule, source, placed: placed), [
      for (final (name, inside) in names)
        isViolationOf(rule.name, rangeOfText(source, name, inside: inside)),
    ]);
  }

  group('top_level_shadows_inherited_member declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'top_level_shadows_inherited_member');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('top_level_shadows_inherited_member reports', () {
    test(
      'a read of a top-level variable named like an inherited getter, at '
      'the name, with the message and the how-to-fix text of the rule',
      () async {
        const source = '''
int size = 1;

class Sized {
  int get size => 2;
}

class Reader extends Sized {
  int read() => size;
}
''';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(
            rule.name,
            rangeOfText(source, 'size', inside: '=> size;'),
          ),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a call of a top-level function, a write of a top-level setter, a '
        'member of a mixin, of the interface of an abstract class, of the '
        'type an extension extends, and a declaration of an import', () async {
      await expectReported(
        '''
import 'tools.dart';

void reset() {}
int counter = 0;

class Base {
  void reset() {}
  set counter(int value) {}
}

mixin Logs {
  void log(String text) {}
}

abstract interface class Clock {
  int get now;
}

class Worker extends Base with Logs {
  void run() {
    reset();
    counter = 3;
    log('ran');
  }
}

abstract class Watch implements Clock {
  int later() => now + 1;
}

extension Twice on Base {
  void again() => reset();
}
''',
        [
          ('reset', 'reset();\n    counter'),
          ('counter', 'counter = 3'),
          ('log', "log('ran')"),
          ('now', 'now + 1'),
          ('reset', '=> reset()'),
        ],
        placed: const Placed(
          beside: {
            'lib/tools.dart': '''
void log(String text) {}
int get now => 0;
''',
          },
        ),
      );
    });

    test('a name in a constructor body and in the initializer of a late '
        'field', () async {
      await expectReported(
        '''
int limit = 1;

class Limited {
  int get limit => 2;
}

class Gate extends Limited {
  Gate() {
    print(limit);
  }

  late final int twice = limit * 2;
}
''',
        [('limit', '(limit)'), ('limit', 'limit * 2')],
      );
    });
  });

  group('top_level_shadows_inherited_member is silent for', () {
    test('a class that declares the member itself, a name written with this '
        'or with a prefix, and a name in a comment', () async {
      expect(
        await violationsOf(rule, '''
import 'tools.dart' as tools;

int size = 1;

class Sized {
  int get size => 2;
}

class Own extends Sized {
  @override
  int get size => 3;

  int read() => size;
}

class Reader extends Sized {
  /// Reads [size].
  int read() => this.size + tools.size;
}
''', placed: const Placed(beside: {'lib/tools.dart': 'int size = 0;\n'})),
        isEmpty,
      );
    });

    test('a static method, the initializer of a field that is not late, and '
        'a static member of a superclass', () async {
      await expectReported('''
int size = 1;
int count = 1;

class Sized {
  int get size => 2;
  static int count = 3;
}

class Reader extends Sized {
  static int read() => size;

  final int first = size;

  int total() => count;
}
''', []);
    });

    test('a call with arguments the inherited method cannot take', () async {
      await expectReported('''
void shuffle(List<int> list, int start, [int? seed]) {}
void sort({required bool descending}) {}

class Deck {
  void shuffle([int? seed]) {}
  void sort() {}
}

class Hand extends Deck {
  void mix() => shuffle([1], 0);
  void order() => sort(descending: true);
}
''', []);
    });

    test('a read where the inherited member is only a setter, and a private '
        'member of a class of another library', () async {
      await expectReported(
        '''
import 'base.dart';

int value = 1;
int _hidden = 2;

class Writer {
  set value(int next) {}
}

class Reader extends Writer {
  int read() => value;
}

class Peek extends Base {
  int read() => _hidden;
}
''',
        [],
        placed: const Placed(
          beside: {
            'lib/base.dart': '''
class Base {
  int get _hidden => 0;

  int show() => _hidden;
}
''',
          },
        ),
      );
    });
  });
}
