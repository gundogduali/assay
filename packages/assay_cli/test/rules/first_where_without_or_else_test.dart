import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = FirstWhereWithoutOrElse();

  /// Asserts that the rule reports [source], placed as [placed] says,
  /// exactly at [texts], each the first appearance of its text.
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Placed placed = const Placed(),
  }) async {
    expect(await violationsOf(rule, source, placed: placed), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('first_where_without_or_else declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'first_where_without_or_else');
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

  group('first_where_without_or_else reports', () {
    test('a firstWhere of a list without an orElse, at the name of the '
        'member, with a message and a how-to-fix text that name it', () async {
      const source = '''
int firstAbove(List<int> values, int limit) =>
    values.firstWhere((value) => value > limit);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'firstWhere')),
      ]);
      expect(
        violations.single.message,
        "'firstWhere' throws a StateError when no element matches, and this "
        "call gives it no 'orElse'.",
      );
      expect(
        violations.single.howToFix,
        "Use 'firstWhereOrNull' of package:collection and handle null, or "
        "give 'firstWhere' an 'orElse'.",
      );
    });

    test('lastWhere and singleWhere, of a set, of what a filter kept and of '
        'a nullable list, an orElse that is the literal null, and a try '
        'that catches another error or holds the lookup in a function '
        'literal', () async {
      const source = '''
void find(Set<String> names, List<int>? maybe, List<int> values) {
  print(names.lastWhere((name) => name.isEmpty));
  print(values.where((value) => value > 0).singleWhere((value) => value < 9));
  print(maybe?.firstWhere((value) => value > 1));
  print(values.lastWhere((value) => value > 2, orElse: null));
  try {
    print(values.singleWhere((value) => value > 3));
  } on FormatException {
    print('none');
  }
  try {
    print(() => values.firstWhere((value) => value > 4));
  } on StateError {
    print('none');
  }
}
''';
      Matcher at(String member, String inside) =>
          isViolationOf(rule.name, rangeOfText(source, member, inside: inside));

      expect(await violationsOf(rule, source), [
        at('lastWhere', 'lastWhere((name)'),
        at('singleWhere', 'singleWhere((value) => value < 9'),
        at('firstWhere', 'firstWhere((value) => value > 1'),
        at('lastWhere', 'lastWhere((value) => value > 2'),
        at('singleWhere', 'singleWhere((value) => value > 3'),
        at('firstWhere', 'firstWhere((value) => value > 4'),
      ]);
    });

    test('singleWhere with a message and a how-to-fix text that say it also '
        'throws where more than one element matches', () async {
      const source = '''
int onlyAbove(List<int> values, int limit) =>
    values.singleWhere((value) => value > limit);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'singleWhere')),
      ]);
      expect(
        violations.single.message,
        "'singleWhere' throws a StateError when no element matches and when "
        "more than one does, and this call gives it no 'orElse', which covers "
        'only the first.',
      );
      expect(
        violations.single.howToFix,
        "Use 'singleWhereOrNull' of package:collection and handle null, which "
        'it gives where no element or more than one matches.',
      );
    });

    test('a lookup whose test any was asked of another receiver, with '
        'another test, or where it is not known true', () async {
      const source = '''
void find(List<int> values, List<int> others) {
  if (others.any((value) => value > 1)) {
    print(values.firstWhere((value) => value > 1));
  }
  if (values.any((value) => value > 0)) {
    print(values.lastWhere((value) => value > 2));
  }
  if (values.any((value) => value > 3)) {
    print('found');
  } else {
    print(values.firstWhere((value) => value > 3));
  }
}
''';
      Matcher at(String member, String inside) =>
          isViolationOf(rule.name, rangeOfText(source, member, inside: inside));

      expect(await violationsOf(rule, source), [
        at('firstWhere', 'firstWhere((value) => value > 1'),
        at('lastWhere', 'lastWhere((value) => value > 2'),
        at('firstWhere', 'firstWhere((value) => value > 3'),
      ]);
    });
  });

  group('first_where_without_or_else does not report', () {
    test('a lookup with an orElse, and one in a try that catches a '
        'StateError, an Error or everything', () async {
      await expectReported('''
void find(List<int> values) {
  print(values.firstWhere((value) => value > 0, orElse: () => -1));
  try {
    print(values.firstWhere((value) => value > 1));
  } on StateError {
    print('none');
  }
  try {
    print(values.lastWhere((value) => value > 2));
  } on Error catch (error) {
    print(error);
  }
  try {
    print(values.singleWhere((value) => value > 3));
  } catch (error) {
    print(error);
  }
}
''', []);
    });

    test('a member of the same name of another class, and of a '
        'stream', () async {
      await expectReported('''
class Shelf {
  String firstWhere(bool Function(String) test) => '';
}

Future<void> find(Shelf shelf, Stream<int> values) async {
  print(shelf.firstWhere((name) => name.isEmpty));
  print(await values.firstWhere((value) => value > 0));
}
''', []);
    });

    test('a lookup where any of the same receiver with the same test is '
        'known true: in the then-part of an if or a conditional, on the right '
        'of &&, and after an early exit', () async {
      await expectReported('''
int? find(List<int> values, Set<String> names) {
  if (values.any((value) => value > 1)) {
    print(values.firstWhere((value) => value > 1));
  }
  final name = names.any((name) => name.isEmpty)
      ? names.singleWhere((name) => name.isEmpty)
      : '';
  final found =
      values.any((value) => value > 2) &&
      values.lastWhere((value) => value > 2) > 9;
  print([name, found]);
  if (!values.any((value) => value > 3)) return null;
  return values.firstWhere((value) => value > 3);
}
''', []);
    });

    test('a lookup in a test directory', () async {
      await expectReported(
        '''
int firstAbove(List<int> values) => values.firstWhere((value) => value > 1);
''',
        [],
        placed: const Placed(path: 'test/lookups_test.dart'),
      );
    });
  });

  group("first_where_without_or_else, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
void find(List<int> values) {
  // The list always holds a value above zero.
  // ignore: first_where_without_or_else
  print(values.firstWhere((value) => value > 0));
  print(values.firstWhere((value) => value > 0));
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'firstWhere', occurrence: 1),
        ),
      ]);
    });
  });
}
