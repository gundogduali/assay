import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = DuplicateLocalValue();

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

  const size = '''
class Size {
  const Size(this.width, this.height);

  final double width;
  final double height;
}
''';

  group('duplicate_local_value declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'duplicate_local_value');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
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

  group('duplicate_local_value reports', () {
    test('a local given the value of an earlier one by the same code, at its '
        'name, with a message that names the earlier one', () async {
      const source =
          '''
$size
double area(Size size) {
  final w = size.width;
  final h = size.width;
  return w * h;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'h', inside: 'final h')),
      ]);
      expect(
        violations.single.message,
        "This variable is given the same value as 'w', by the same code, and "
        'nothing between them changes it.',
      );
      expect(
        violations.single.howToFix,
        "Use 'w', or write the value that was meant here.",
      );
    });

    test('operators of the core library, a final field through this, a '
        'second variable of one declaration, and a member of the core '
        'library with only repeatable declarations between', () async {
      await expectReported(
        '''
$size
class Box {
  Box(this.size);

  final Size size;

  double sum(double a, double b, List<int> items) {
    final first = a + b * 2;
    final scale = 3;
    final second = a + b * 2;
    final wide = this.size.width, alsoWide = this.size.width;
    final count = items.length;
    const limit = 10;
    final total = items.length;
    return first + second + wide + alsoWide + count + total + scale + limit;
  }
}
''',
        [
          ('second', 'final second'),
          ('alsoWide', 'alsoWide ='),
          ('total', 'final total'),
        ],
      );
    });
  });

  group('duplicate_local_value is silent for', () {
    test('values that read no variable, copies of one name, and late '
        'variables', () async {
      await expectReported('''
int counters(int x) {
  var i = 0;
  var j = 0;
  final a = x;
  final b = x;
  late final c = x + 1;
  late final d = x + 1;
  i++;
  j++;
  return i + j + a + b + c + d;
}
''', []);
    });

    test('a variable assigned again, a value whose local is assigned in the '
        'function, and a starting value of a loop', () async {
      await expectReported('''
$size
double range(List<double> values, Size size, double x) {
  var low = values.length + 0.0;
  var high = values.length + 0.0;
  for (final value in values) {
    if (value < low) low = value;
    if (value > high) high = value;
  }
  final before = x * 2;
  x = x + 1;
  final after = x * 2;
  return low + high + before + after;
}
''', []);
    });

    test('a member of the core library with a call between, which may change '
        'it, and values that are no repeatable code: a getter, an index, a '
        'call and a new object', () async {
      await expectReported('''
class Clock {
  int get now => DateTime.now().millisecondsSinceEpoch;
}

int sample(List<int> items, Clock clock, Map<String, int> map) {
  final before = items.length;
  items.add(1);
  final after = items.length;
  final t1 = clock.now;
  final t2 = clock.now;
  final m1 = map['a'];
  final m2 = map['a'];
  final s1 = items.toString();
  final s2 = items.toString();
  final l1 = [items.length];
  final l2 = [items.length];
  return before + after + t1 + t2 + m1! + m2! + s1.length + s2.length +
      l1.length + l2.length;
}
''', []);
    });

    test('two variables in different blocks', () async {
      await expectReported('''
$size
double pick(Size size, bool wide) {
  final w = size.width;
  if (wide) {
    final again = size.width;
    return again;
  }
  return w;
}
''', []);
    });
  });
}
