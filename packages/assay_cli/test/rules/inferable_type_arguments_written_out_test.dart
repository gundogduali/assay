import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = InferableTypeArgumentsWrittenOut();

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

  group('inferable_type_arguments_written_out declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'inferable_type_arguments_written_out');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix.description, 'Delete the type arguments');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('inferable_type_arguments_written_out reports', () {
    test('type arguments of a literal that initializes a field of that '
        'type, at the type arguments, with the message and the how-to-fix '
        'text of the rule', () async {
      const source = '''
class Prices {
  final Map<String, int> _byName = <String, int>{};
  int get count => _byName.length;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, '<String, int>', inside: '= <String, int>'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a top-level variable, a default value, an assignment, an argument, '
        'a return and an arrow body, and a constructor call', () async {
      await expectReported(
        '''
class Box<T> {
  Box(this.value);
  final T value;
}

final List<String> names = const <String>['a'];

late Box<int> box;

void take(Set<int> ids, {List<int> extra = const <int>[]}) {}

Map<String, Object> encode() {
  box = Box<int>(1);
  take(<int>{1});
  return <String, Object>{'a': 1};
}

List<int> empty() => <int>[];
''',
        [
          ('<String>', "const <String>['a']"),
          ('<int>', 'const <int>[]'),
          ('<int>', 'Box<int>(1)'),
          ('<int>', '<int>{1}'),
          ('<String, Object>', "<String, Object>{'a'"),
          ('<int>', '=> <int>[]'),
        ],
      );
    });
  });

  group('inferable_type_arguments_written_out is silent for', () {
    test('a place of a wider type, a variable without a written type, a '
        'local variable, which omit_local_variable_types judges, and type '
        'arguments the place does not give', () async {
      await expectReported('''
final Iterable<int> wider = <int>[];
final untyped = <int>[];

void build() {
  final List<int> local = <int>[];
  print(local);
}

List<num> other() => <int>[];
''', []);
    });

    test('an argument of a generic function or constructor, whose type '
        'arguments come from the argument, and a return of an async '
        'function, a generator and a function literal', () async {
      await expectReported('''
class Box<T> {
  Box(this.items);
  final List<T> items;
}

T first<T>(List<T> items) => items.first;

Object use() {
  final value = first(<int>[1]);
  final box = Box(<String>['a']);
  return [value, box];
}

Future<List<int>> later() async => <int>[];

Iterable<List<int>> lists() sync* {
  yield <int>[];
}

List<int> Function() maker = () => <int>[];
''', []);
    });
  });

  group(
    "the fix of inferable_type_arguments_written_out in assay's engine",
    () {
      test(
        'deletes the type arguments of a literal and of a constructor call',
        () async {
          expect(
            await fixedSource(rule, '''
class Box<T> {
  Box(this.value);
  final T value;
}

final Map<String, int> prices = <String, int>{};
final Box<int> box = Box<int>(1);
'''),
            '''
class Box<T> {
  Box(this.value);
  final T value;
}

final Map<String, int> prices = {};
final Box<int> box = Box(1);
''',
          );
        },
      );

      test(
        'is not offered where a comment stands in the type arguments',
        () async {
          const source = '''
final List<int> ids = </* ids */ int>[];
''';
          expect(await violationsOf(rule, source), hasLength(1));
          expect(await fixedSource(rule, source), source);
        },
      );
    },
  );
}
