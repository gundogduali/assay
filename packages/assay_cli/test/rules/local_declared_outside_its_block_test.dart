import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = LocalDeclaredOutsideItsBlock();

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

  group('local_declared_outside_its_block declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, without a fix and without rule parameters of its own', () {
      expect(rule.name, 'local_declared_outside_its_block');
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

  group('local_declared_outside_its_block reports', () {
    test(
      'a variable of a constant value that only the block of an if uses, '
      'at its name, with the message and the how-to-fix text of the rule',
      () async {
        const source = r'''
void show(bool total, int sum) {
  const label = 'Total';
  if (total) {
    print('$label: $sum');
  }
}
''';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(
            rule.name,
            rangeOfText(source, 'label', inside: 'const label'),
          ),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('a variable without an initializer, one of parameters and '
        'operators, one of a collection literal, and one used in a closure '
        'or a loop inside the block, which moves before them', () async {
      await expectReported(
        '''
int pick(bool wide, int width, List<int> items) {
  int result;
  final doubled = width * 2 + 1;
  final seen = <int>[];
  final limit = width > 4 ? width : 4;
  if (wide) {
    result = doubled;
    for (final item in items) {
      if (item > limit) seen.add(item);
    }
    items.forEach((item) => print(seen.length + item));
    return result + seen.length;
  }
  return 0;
}
''',
        [
          ('result', 'int result'),
          ('doubled', 'final doubled'),
          ('seen', 'final seen'),
          ('limit', 'final limit'),
        ],
      );
    });

    test('a variable that only a try block or an else block uses', () async {
      await expectReported(
        '''
int parse(String text, bool strict) {
  var tries = 0;
  try {
    tries++;
    return int.parse(text) + tries;
  } on FormatException {
    final fallback = 0;
    if (strict) {
      print('strict');
    } else {
      print(fallback);
    }
    return -1;
  }
}
''',
        [('tries', 'var tries'), ('fallback', 'final fallback')],
      );
    });
  });

  group('local_declared_outside_its_block is silent for', () {
    test(
      'a variable used outside the inner block too, or in two blocks',
      () async {
        await expectReported('''
int pick(bool wide, int width) {
  final doubled = width * 2;
  if (wide) {
    return doubled;
  }
  final other = width + 1;
  if (width > 1) {
    print(other);
  } else {
    print(other);
  }
  return doubled;
}
''', []);
      },
    );

    test('an initializer that calls, reads a getter or a field, indexes, '
        'casts, divides with ~/ or %, or interpolates a value of no core '
        'type', () async {
      await expectReported(r'''
class Box {
  int size = 1;
  Object item = 'a';
}

void show(bool wide, Box box, List<int> items, int n, Object any) {
  final a = items.length;
  final b = box.size;
  final c = items[0];
  final g = '$any';
  final d = any as int;
  final e = n ~/ 2;
  final f = n % 2;
  final h = DateTime.now();
  if (wide) {
    print([a, b, c, d, e, f, g, h]);
  }
}
''', []);
    });

    test('an initializer that reads a local written before the block or by '
        'its condition, or captured by a closure', () async {
      await expectReported('''
void show(bool wide, int width) {
  var size = width;
  final before = size + 1;
  size = 0;
  if (wide) {
    print(before);
  }

  var count = width;
  final copy = count;
  if ((count = 2) > 1) {
    print(copy);
  }

  var later = width;
  final snapshot = later;
  void bump() => later++;
  bump();
  if (wide) {
    print(snapshot);
  }
}
''', []);
    });

    test('a block that is the body of a loop or of a function literal, a '
        'single statement without a block, a late variable, and a variable '
        'declared with another', () async {
      await expectReported('''
void show(bool wide, List<int> items) {
  const step = 2;
  for (final item in items) {
    print(item + step);
  }
  const gap = 3;
  items.forEach((item) {
    print(item + gap);
  });
  const lone = 4;
  if (wide) print(lone);
  late final lazy = 5;
  if (wide) {
    print(lazy);
  }
  final one = 1, two = 2;
  if (wide) {
    print(one + two);
  }
}
''', []);
    });

    test('a block that declares a name the initializer reads or the name of '
        'the variable', () async {
      await expectReported('''
void show(bool wide, int width) {
  final doubled = width * 2;
  if (wide) {
    final width = 3;
    print(doubled + width);
  }
}
''', []);
    });
  });
}
