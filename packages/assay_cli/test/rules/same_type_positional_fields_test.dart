import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = SameTypePositionalFields();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('same_type_positional_fields declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'same_type_positional_fields');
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

  group('same_type_positional_fields reports', () {
    test('the record type a public function returns, at the record type, '
        'with a message and a how-to-fix text about records', () async {
      const source = '''
(double, double) locate(String place) => (41.0, 29.0);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, '(double, double)')),
      ]);
      expect(
        violations.single.message,
        'Two positional fields of this record have the same type, so their '
        'values can be swapped and the code still compiles.',
      );
      expect(
        violations.single.howToFix,
        "Name the fields, such as '({double lat, double lng})'.",
      );
    });

    test('a record type of a public type alias, of a parameter, a field, a '
        'variable at the top level and a constructor, inside a type '
        'argument or a function type, and the representation of an '
        'extension type, also where only nullability differs', () async {
      const source = '''
typedef Range = (int, int);

class Map2 {
  Map2(this.corners, (String, String) labels);

  final List<(int, int?)> corners;

  void move((num, num, String) by) {}

  void each(void Function((bool, bool) pair) visit) {}
}

(String, String)? lastPair;

extension type Point((double, double) xy) {}
''';
      Matcher at(String record, {String? inside}) =>
          isViolationOf(rule.name, rangeOfText(source, record, inside: inside));

      expect(await violationsOf(rule, source), [
        at('(int, int)'),
        at('(String, String)', inside: '(String, String) labels'),
        at('(int, int?)'),
        at('(num, num, String)'),
        at('(bool, bool)'),
        at('(String, String)?', inside: '(String, String)? lastPair'),
        at('(double, double)'),
      ]);
    });

    test('a public alias of a function type with two positional parameters '
        'of the same type, new or old style, at the name of the alias, with '
        'a message and a how-to-fix text about parameters', () async {
      const source = '''
typedef Move = void Function(int from, int to);
typedef int Combine(int left, [int? right]);
typedef Pick<T> = T Function(T first, T second, String from, String to);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'Move')),
        isViolationOf(rule.name, rangeOfText(source, 'Combine')),
        isViolationOf(rule.name, rangeOfText(source, 'Pick')),
      ]);
      expect(
        violations.first.message,
        'Two positional parameters of this function type have the same '
        'type, so the arguments can be swapped and the code still '
        'compiles.',
      );
      expect(violations.first.howToFix, 'Make the parameters named.');
    });

    test('a declaration once, at the name of an alias of a function type '
        'before the record types in it, and at the first record type of any '
        'other', () async {
      const source = '''
typedef Swap = void Function((int, int) from, (int, int) to);
typedef Span = (int, int) Function(int from, int to);
typedef Segment = ((double, double), (double, double));

(int, int) moved((int, int) from) => from;
''';
      Matcher at(String text, {String? inside}) =>
          isViolationOf(rule.name, rangeOfText(source, text, inside: inside));

      expect(await violationsOf(rule, source), [
        at('Swap'),
        at('Span'),
        at('((double, double), (double, double))'),
        at('(int, int)', inside: '(int, int) moved'),
      ]);
    });
  });

  group('same_type_positional_fields does not report', () {
    test('a record type in a body, of a local variable, in the initializer '
        'of a field, of a private declaration or a member of a private '
        'class, or of an extension without a name', () async {
      await expectReported('''
typedef _Pair = (int, int);

class Board {
  final cells = <(int, int)>[];

  (int, int) _corner() => (0, 0);

  void walk() {
    final (int, int) start = (1, 2);
    print(start);
    print(_corner());
  }
}

class _Grid {
  (int, int) size() => (3, 3);
}

extension on String {
  (String, String) split2() => (this, this);
}

(int, int) _origin() => (0, 0);

void main() {
  (int, int) local() => (1, 1);
  _Pair? pair;
  print([pair, local(), _origin(), _Grid().size(), 'a'.split2()]);
}
''', []);
    });

    test('named fields and parameters, fields and parameters of different '
        'types, a use of an alias, an alias of a function type over a type '
        'parameter, and a private alias of a function type', () async {
      await expectReported('''
typedef Place = ({double lat, double lng});
typedef Move = void Function({required int from, required int to});
typedef Compare<T> = int Function(T a, T b);
typedef Parse = int Function(String text, int radix);
typedef _Step = void Function(int from, int to);

(String, int) entry() => ('a', 1);

(double, {double lng}) half() => (1.0, lng: 2.0);

Place place(Place from, _Step? step) => from;
''', []);
    });

    test('a record type whose repeated positional fields are typed by a type '
        'parameter', () async {
      await expectReported('''
typedef Pair<T> = (T, T);

(T, T, String) twice<T>(T value) => (value, value, 'twice');

class Swapper<K> {
  (K, K) swap(K a, K b) => (b, a);
}
''', []);
    });
  });

  group("same_type_positional_fields, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
// The pair follows the order of the database row.
// ignore: same_type_positional_fields
(int, int) first() => (1, 2);
(int, int) second() => (3, 4);
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, '(int, int)', occurrence: 1),
        ),
      ]);
    });
  });
}
