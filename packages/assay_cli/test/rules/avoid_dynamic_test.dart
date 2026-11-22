import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AvoidDynamic();

  /// A violation that covers the word `dynamic` at [line]:[column].
  Matcher reportedAt(int line, int column) => isViolationOf(
    'avoid_dynamic',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + 'dynamic'.length,
    ),
  );

  group('avoid_dynamic declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'avoid_dynamic');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter allow_json_maps, true by default', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'allow_json_maps'],
      );

      final allowJsonMaps = rule.parameterSchema.find('allow_json_maps');
      expect(allowJsonMaps, isA<BoolRuleParameter>());
      expect(allowJsonMaps?.defaultValue, isTrue);
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(rule.documentationAddress.pathSegments.last, 'avoid_dynamic');
    });
  });

  group('avoid_dynamic reports', () {
    test('a return type, with the message and the how-to-fix text of the '
        'rule', () async {
      final violations = await violationsOf(rule, '''
dynamic parse(String text) => text;
''');

      expect(violations, [reportedAt(1, 1)]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a variable, a field, a parameter and a local variable', () async {
      final violations = await violationsOf(rule, '''
dynamic counter = 0;

class Box {
  dynamic content;

  void put(dynamic value) {
    dynamic local = value;
    content = local;
  }
}
''');

      expect(violations, [
        reportedAt(1, 1),
        reportedAt(4, 3),
        reportedAt(6, 12),
        reportedAt(7, 5),
      ]);
    });

    test('a type argument of a type, of a literal, of a call and of the '
        'type of a cast', () async {
      final violations = await violationsOf(rule, '''
List<dynamic> items = [];

final values = <dynamic>[];

final copies = items.map<dynamic>((item) => item);

Future<dynamic> load() async => null;

Object? cast(Object? value) => value as List<dynamic>;

final listType = List<dynamic>;
''');

      expect(violations, [
        reportedAt(1, 6),
        reportedAt(3, 17),
        reportedAt(5, 26),
        reportedAt(7, 8),
        reportedAt(9, 46),
        reportedAt(11, 23),
      ]);
    });

    test('a return type, a parameter and a field of a function type or a '
        'record type', () async {
      final violations = await violationsOf(rule, '''
typedef Handler = dynamic Function(dynamic event);

void listen(void Function(dynamic) callback) {}

(dynamic, {dynamic named}) pair() => (1, named: 2);
''');

      expect(violations, [
        reportedAt(1, 19),
        reportedAt(1, 36),
        reportedAt(3, 27),
        reportedAt(5, 2),
        reportedAt(5, 12),
      ]);
    });

    test('a variable of a loop, of a pattern and of a destructuring '
        'declaration', () async {
      final violations = await violationsOf(rule, '''
void walk(List<Object?> values, Object? value) {
  for (dynamic item in values) {
    print(item);
  }
  if (value case dynamic matched) {
    print(matched);
  }
  final (dynamic left, right) = (1, 2);
  print([left, right]);
}
''');

      expect(violations, [
        reportedAt(2, 8),
        reportedAt(5, 18),
        reportedAt(8, 10),
      ]);
    });

    test('the representation type of an extension type', () async {
      final violations = await violationsOf(rule, '''
extension type Json(dynamic value) {}
''');

      expect(violations, [reportedAt(1, 21)]);
    });

    test('the word behind an import prefix', () async {
      final violations = await violationsOf(rule, '''
import 'dart:core' as core;

core.dynamic counter = 0;
''');

      expect(violations, [reportedAt(3, 6)]);
    });

    test('a dynamic type argument of anything that is not a '
        'Map<String, dynamic>', () async {
      final violations = await violationsOf(rule, '''
Map<dynamic, dynamic> anything = {};

Map<int, dynamic> byId = {};

Map<String?, dynamic> byNullableName = {};

Map<String, List<dynamic>> lists = {};

final ids = <int, dynamic>{};

class Table<K, V> {}

Table<String, dynamic>? table;
''');

      expect(violations, [
        reportedAt(1, 5),
        reportedAt(1, 14),
        reportedAt(3, 10),
        reportedAt(5, 14),
        reportedAt(7, 18),
        reportedAt(9, 19),
        reportedAt(13, 15),
      ]);
    });

    test('a type alias whose type arguments are not written as the String '
        'and the dynamic of a Map<String, dynamic>', () async {
      final violations = await violationsOf(rule, '''
typedef Keyed<V> = Map<String, V>;

typedef Flipped<V, K> = Map<K, V>;

typedef Lookup<K, V> = Map<K, V>;

typedef Named<A, V> = Map<String, V>;

Keyed<dynamic> json = {};

Flipped<String, dynamic> flipped = {};

Lookup<String, dynamic> lookup = {};

Named<int, dynamic> named = {};
''');

      expect(violations, [
        reportedAt(9, 7),
        reportedAt(11, 17),
        reportedAt(15, 12),
      ]);
    });

    test('a dynamic type argument of a call whose result is a '
        'Map<String, dynamic> without the pair being written', () async {
      final violations = await violationsOf(rule, '''
Map<String, T> make<T>() => {};

Map<K, V> pair<K, V>() => {};

final made = make<dynamic>();

final listed = <dynamic>[];

final paired = pair<String, dynamic>();

final swapped = pair<dynamic, String>();
''');

      expect(violations, [
        reportedAt(5, 19),
        reportedAt(7, 17),
        reportedAt(11, 22),
      ]);
    });

    test('Map<String, dynamic> when allow_json_maps is false', () async {
      final violations = await violationsOf(
        rule,
        '''
Map<String, dynamic> toJson() => <String, dynamic>{'id': 1};

List<Map<String, dynamic>> rows = [];
''',
        parameters: {'allow_json_maps': false},
      );

      expect(violations, [
        reportedAt(1, 13),
        reportedAt(1, 43),
        reportedAt(3, 18),
      ]);
    });
  });

  group('avoid_dynamic does not report', () {
    test('Map<String, dynamic> as a type, a map literal or the result of a '
        'call', () async {
      final violations = await violationsOf(rule, '''
Map<String, dynamic> toJson() => <String, dynamic>{'id': 1};

List<Map<String, dynamic>> rows = [];

Map<String, dynamic>? cached;

Object? idOf(Object? raw) => raw is Map<String, dynamic> ? raw['id'] : null;

Map<String, dynamic> keyed(Map<Object?, Object?> raw) =>
    raw.cast<String, dynamic>();

final copy = Map<String, dynamic>.from(const <String, Object?>{});
''');

      expect(violations, isEmpty);
    });

    test('Map<String, dynamic> when allow_json_maps is true', () async {
      final violations = await violationsOf(
        rule,
        '''
Map<String, dynamic> toJson() => <String, dynamic>{'id': 1};
''',
        parameters: {'allow_json_maps': true},
      );

      expect(violations, isEmpty);
    });

    test('a type that is dynamic without the word being written', () async {
      final violations = await violationsOf(rule, '''
var later;

untyped(value) => value;

List raw = [];

final empty = [];

Map loose = {};

final decoded = untyped(1);
''');

      expect(violations, isEmpty);
    });

    test('Object?, Object and void', () async {
      final violations = await violationsOf(rule, '''
Object? anything;

Object describe(Object? value) => value ?? 'nothing';

void nothing(List<Object?> values) {}
''');

      expect(violations, isEmpty);
    });

    test(
      'dynamic as the type of a cast, a type test or an on clause',
      () async {
        final violations = await violationsOf(rule, '''
Object? lengthOf(Object? value) => (value as dynamic).length;

bool always(Object? value) => value is dynamic;

void run(void Function() task) {
  try {
    task();
  } on dynamic catch (error) {
    print(error);
  }
}

void match(Object? value) {
  if (value case dynamic _) {
    print(value);
  }
}
''');

        expect(violations, isEmpty);
      },
    );

    test('dynamic as the type a type alias names, and a use of that '
        'alias', () async {
      final violations = await violationsOf(rule, '''
typedef Json = dynamic;

Json decoded = 1;

List<Json> rows = [];
''');

      expect(violations, isEmpty);
    });

    test('dynamic as the bound of a type parameter or the type an extension '
        'is on', () async {
      final violations = await violationsOf(rule, r'''
class Holder<T extends dynamic> {}

extension Describe on dynamic {
  String get described => '$this';
}
''');

      expect(violations, isEmpty);
    });

    test('dynamic as an expression', () async {
      final violations = await violationsOf(rule, '''
Type get top => dynamic;

bool isDynamic(Type type) => type == dynamic;
''');

      expect(violations, isEmpty);
    });

    test('the word in a name, a string or a comment', () async {
      final violations = await violationsOf(rule, '''
// A dynamic value would hide the type.

/// Says whether the layout is dynamic.
const dynamicLabel = 'dynamic';

bool isDynamicLayout(String dynamicName) => dynamicName == dynamicLabel;
''');

      expect(violations, isEmpty);
    });
  });
}
