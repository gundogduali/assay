import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = UnreachableExtensionMember();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text, or of its text inside the first
  /// appearance of the text after it in [inside].
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Map<String, String> inside = const {},
  }) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(
          rule.name,
          rangeOfText(source, text, inside: inside[text]),
        ),
    ]);
  }

  group('unreachable_extension_member declares', () {
    test(
      'that it is an advisory Dart rule whose lowest preset is '
      'recommended, without a fix and without rule parameters of its own',
      () {
        expect(rule.name, 'unreachable_extension_member');
        expect(rule.tier, Tier.advisory);
        expect(rule.scope, RuleScope.dart);
        expect(rule.lowestPreset, Preset.recommended);
        expect(rule.fix, isNull);
        expect(rule.parameterSchema.own, isEmpty);
      },
    );

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('unreachable_extension_member reports', () {
    test('a getter the extended type has, at its name, with the message and '
        'the how-to-fix text of the rule', () async {
      const source = '''
extension Counted on String {
  int get length => 0;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'length')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a method an interface of the type declares, a getter named like a '
        'method of it, a setter, an operator, and a member of an inherited '
        "class of the project's own", () async {
      await expectReported(
        '''
class Shape {
  double area() => 0;
}

class Square extends Shape {}

extension Lists on List<int> {
  bool contains(Object? element) => false;
  int get add => 0;
  set length(int value) {}
  List<int> operator +(List<int> other) => this;
}

extension Squares on Square {
  double area() => 1;
}
''',
        ['contains', 'add', 'length', '+', 'area'],
        inside: {'area': 'double area() => 1'},
      );
    });

    test('a member of a private extension that its file refers to', () async {
      await expectReported(
        '''
extension _Trimmed on String {
  String trim() => this;

  String tidy() => trim();
}

String tidied(String text) => text.tidy();
''',
        ['trim'],
      );
    });
  });

  group('unreachable_extension_member is silent for', () {
    test('a member the type does not have, and a static member', () async {
      await expectReported('''
extension Words on String {
  int get wordCount => split(' ').length;
  static int length(String text) => text.length;
}
''', []);
    });

    test('an extension on a nullable type, on a type parameter, on a '
        'function type and on a record type', () async {
      await expectReported(r'''
extension Maybe on String? {
  int get length => this?.length ?? 0;
}

extension Anything<T> on T {
  String toText() => '$this';
}

extension Calls on void Function() {
  void call() {}
}

extension Pairs on (int, int) {
  int get $1 => 0;
}
''', []);
    });

    test('a setter where the type has only a getter, and a getter where it '
        'has only a setter', () async {
      await expectReported('''
class Reading {
  int get value => 0;
  set target(int value) {}
}

extension Writing on Reading {
  set value(int next) {}
  int get target => 0;
}
''', []);
    });

    test('a member of an unnamed or a private extension that nothing refers '
        "to, which is the analyzer's unused_element", () async {
      await expectReported('''
extension on String {
  int get length => 0;
}

extension _Hidden on String {
  bool get isEmpty => false;
}
''', []);
    });

    test('a private member named like a private member of a class of another '
        'library', () async {
      expect(
        await violationsOf(
          rule,
          '''
import 'other.dart';

extension Peek on Other {
  int get _secret => 1;

  int reveal() => _secret;
}
''',
          placed: const Placed(
            beside: {
              'lib/other.dart': '''
class Other {
  int get _secret => 0;

  int show() => _secret;
}
''',
            },
          ),
        ),
        isEmpty,
      );
    });
  });
}
