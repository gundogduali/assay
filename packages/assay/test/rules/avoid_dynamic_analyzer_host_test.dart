import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `avoid_dynamic`. They state the same places as
/// the own-harness tests in `avoid_dynamic_test.dart`; the two files are kept
/// in step.
void main() {
  const rule = AvoidDynamic();

  /// The range of the word `dynamic` at [line]:[column].
  ViolationRange at(int line, int column) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + 'dynamic'.length,
  );

  /// Asserts that the rule reports [source] at exactly [places], under the
  /// rule parameters [parameters] over its defaults.
  Future<void> expectViolations(
    String source,
    List<ViolationRange> places, {
    Map<String, Object?> parameters = const {},
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(source, places),
    parameters: SetRuleParameters(values: parameters),
  );

  group('avoid_dynamic reports in the analyzer host', () {
    test('a return type, with the message and the how-to-fix text of the '
        'rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
dynamic parse(String text) => text;
''',
          [at(1, 1)],
        );

        final diagnostic = host.result.diagnostics.single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a variable, a field, a parameter and a local variable', () async {
      await expectViolations(
        '''
dynamic counter = 0;

class Box {
  dynamic content;

  void put(dynamic value) {
    dynamic local = value;
    content = local;
  }
}
''',
        [at(1, 1), at(4, 3), at(6, 12), at(7, 5)],
      );
    });

    test('a type argument of a type, of a literal, of a call and of the '
        'type of a cast', () async {
      await expectViolations(
        '''
List<dynamic> items = [];

final values = <dynamic>[];

final copies = items.map<dynamic>((item) => item);

Future<dynamic> load() async => null;

Object? cast(Object? value) => value as List<dynamic>;

final listType = List<dynamic>;
''',
        [at(1, 6), at(3, 17), at(5, 26), at(7, 8), at(9, 46), at(11, 23)],
      );
    });

    test('a return type, a parameter and a field of a function type or a '
        'record type', () async {
      await expectViolations(
        '''
typedef Handler = dynamic Function(dynamic event);

void listen(void Function(dynamic) callback) {}

(dynamic, {dynamic named}) pair() => (1, named: 2);
''',
        [at(1, 19), at(1, 36), at(3, 27), at(5, 2), at(5, 12)],
      );
    });

    test('a variable of a loop, of a pattern and of a destructuring '
        'declaration', () async {
      await expectViolations(
        '''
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
''',
        [at(2, 8), at(5, 18), at(8, 10)],
      );
    });

    test('the representation type of an extension type', () async {
      await expectViolations(
        '''
extension type Json(dynamic value) {}
''',
        [at(1, 21)],
      );
    });

    test('the word behind an import prefix', () async {
      await expectViolations(
        '''
import 'dart:core' as core;

core.dynamic counter = 0;
''',
        [at(3, 6)],
      );
    });

    test('a dynamic type argument of anything that is not a '
        'Map<String, dynamic>', () async {
      await expectViolations(
        '''
Map<dynamic, dynamic> anything = {};

Map<int, dynamic> byId = {};

Map<String?, dynamic> byNullableName = {};

Map<String, List<dynamic>> lists = {};

final ids = <int, dynamic>{};

class Table<K, V> {}

Table<String, dynamic>? table;
''',
        [
          at(1, 5),
          at(1, 14),
          at(3, 10),
          at(5, 14),
          at(7, 18),
          at(9, 19),
          at(13, 15),
        ],
      );
    });

    test('a type alias whose type arguments are not written as the String '
        'and the dynamic of a Map<String, dynamic>', () async {
      await expectViolations(
        '''
typedef Keyed<V> = Map<String, V>;

typedef Flipped<V, K> = Map<K, V>;

typedef Lookup<K, V> = Map<K, V>;

typedef Named<A, V> = Map<String, V>;

Keyed<dynamic> json = {};

Flipped<String, dynamic> flipped = {};

Lookup<String, dynamic> lookup = {};

Named<int, dynamic> named = {};
''',
        [at(9, 7), at(11, 17), at(15, 12)],
      );
    });

    test('a dynamic type argument of a call whose result is a '
        'Map<String, dynamic> without the pair being written', () async {
      await expectViolations(
        '''
Map<String, T> make<T>() => {};

Map<K, V> pair<K, V>() => {};

final made = make<dynamic>();

final listed = <dynamic>[];

final paired = pair<String, dynamic>();

final swapped = pair<dynamic, String>();
''',
        [at(5, 19), at(7, 17), at(11, 22)],
      );
    });

    test('Map<String, dynamic> when allow_json_maps is false', () async {
      await expectViolations(
        '''
Map<String, dynamic> toJson() => <String, dynamic>{'id': 1};

List<Map<String, dynamic>> rows = [];
''',
        [at(1, 13), at(1, 43), at(3, 18)],
        parameters: {'allow_json_maps': false},
      );
    });
  });

  group('avoid_dynamic does not report in the analyzer host', () {
    test('Map<String, dynamic> as a type, a map literal or the result of a '
        'call', () async {
      await expectViolations('''
Map<String, dynamic> toJson() => <String, dynamic>{'id': 1};

List<Map<String, dynamic>> rows = [];

Map<String, dynamic>? cached;

Object? idOf(Object? raw) => raw is Map<String, dynamic> ? raw['id'] : null;

Map<String, dynamic> keyed(Map<Object?, Object?> raw) =>
    raw.cast<String, dynamic>();

final copy = Map<String, dynamic>.from(const <String, Object?>{});
''', const []);
    });

    test('Map<String, dynamic> when allow_json_maps is true', () async {
      await expectViolations(
        '''
Map<String, dynamic> toJson() => <String, dynamic>{'id': 1};
''',
        const [],
        parameters: {'allow_json_maps': true},
      );
    });

    test('a type that is dynamic without the word being written', () async {
      await expectViolations('''
var later;

untyped(value) => value;

List raw = [];

final empty = [];

Map loose = {};

final decoded = untyped(1);
''', const []);
    });

    test('Object?, Object and void', () async {
      await expectViolations('''
Object? anything;

Object describe(Object? value) => value ?? 'nothing';

void nothing(List<Object?> values) {}
''', const []);
    });

    test(
      'dynamic as the type of a cast, a type test or an on clause',
      () async {
        await expectViolations('''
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
''', const []);
      },
    );

    test('dynamic as the type a type alias names, and a use of that '
        'alias', () async {
      await expectViolations('''
typedef Json = dynamic;

Json decoded = 1;

List<Json> rows = [];
''', const []);
    });

    test('dynamic as the bound of a type parameter or the type an extension '
        'is on', () async {
      await expectViolations(r'''
class Holder<T extends dynamic> {}

extension Describe on dynamic {
  String get described => '$this';
}
''', const []);
    });

    test('dynamic as an expression', () async {
      await expectViolations('''
Type get top => dynamic;

bool isDynamic(Type type) => type == dynamic;
''', const []);
    });

    test('the word in a name, a string or a comment', () async {
      await expectViolations('''
// A dynamic value would hide the type.

/// Says whether the layout is dynamic.
const dynamicLabel = 'dynamic';

bool isDynamicLayout(String dynamicName) => dynamicName == dynamicLabel;
''', const []);
    });
  });
}
