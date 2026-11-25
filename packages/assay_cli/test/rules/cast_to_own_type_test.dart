import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = CastToOwnType();

  /// Asserts that the rule reports [source] exactly at the [occurrences]
  /// of `cast` in it, counted from the first.
  Future<void> expectReported(String source, List<int> occurrences) async {
    expect(await violationsOf(rule, source), [
      for (final occurrence in occurrences)
        isViolationOf(
          rule.name,
          rangeOfText(source, 'cast', occurrence: occurrence),
        ),
    ]);
  }

  group('cast_to_own_type declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'cast_to_own_type');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the cast');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('cast_to_own_type reports', () {
    test('a cast of a list to its own type, at the name cast, with the '
        'message and the how-to-fix text of the rule', () async {
      const source = '''
List<String> texts(List<String> names) => names.cast<String>();
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'cast')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a cast of a set, an iterable, a map, a stream, a queue and a '
        'nullable list after ?.', () async {
      await expectReported(
        '''
import 'dart:async';
import 'dart:collection';

void all(
  Set<int> counts,
  Iterable<int> values,
  Map<String, int> table,
  Stream<int> events,
  Queue<int> queue,
  List<int>? maybe,
) {
  print(counts.cast<int>());
  print(values.cast<int>());
  print(table.cast<String, int>());
  print(events.cast<int>());
  print(queue.cast<int>());
  print(maybe?.cast<int>());
}
''',
        [0, 1, 2, 3, 4, 5],
      );
    });
  });

  group('cast_to_own_type is silent for', () {
    test('a cast to a wider, a narrower or a non-nullable type, and one of '
        'a dynamic value', () async {
      await expectReported('''
void all(List<int> counts, List<Object> values, List<int?> maybe, dynamic json) {
  print(counts.cast<num>());
  print(values.cast<int>());
  print(maybe.cast<int>());
  print(json.cast<String>());
  print((json as List).cast<String>());
}
''', []);
    });

    test('a cast of a class of the code itself, whose static type the cast '
        'widens', () async {
      await expectReported('''
import 'dart:collection';

class Names extends ListBase<String> {
  final List<String> _names = [];

  @override
  int get length => _names.length;

  @override
  set length(int value) => _names.length = value;

  @override
  String operator [](int index) => _names[index];

  @override
  void operator []=(int index, String value) => _names[index] = value;
}

List<String> all(Names names) => names.cast<String>();
''', []);
    });
  });

  group("the fix of cast_to_own_type in assay's engine", () {
    test('deletes the call', () async {
      expect(
        await fixedSource(rule, '''
List<String> texts(List<String> names) => names.cast<String>();
Map<String, int> table(Map<String, int> values) =>
    values.cast<String, int>();
'''),
        '''
List<String> texts(List<String> names) => names;
Map<String, int> table(Map<String, int> values) =>
    values;
''',
      );
    });

    test('is not offered where a comment stands in the call', () async {
      const source = '''
List<String> texts(List<String> names) => names.cast</* same */ String>();
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
