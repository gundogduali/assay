import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ChainedAssignment();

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

  group('chained_assignment declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'strict, without a fix and without rule parameters of its own', () {
      expect(rule.name, 'chained_assignment');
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

  group('chained_assignment reports', () {
    test('an assignment whose value is an assignment, at the whole chain, '
        'with the message and the how-to-fix text of the rule', () async {
      const source = '''
void reset() {
  var first = 1;
  var second = 2;
  first = second = 0;
  print(first + second);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'first = second = 0')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a chain of three once, a compound assignment, an inner one in '
        'brackets, and fields and indexes as targets', () async {
      await expectReported(
        '''
class Range {
  int low = 0;
  int high = 0;
  final values = [0, 0];

  void collapse(int to) {
    low = high = values[0] = to;
    low += (high = 2);
    values[1] = this.low = 3;
  }
}
''',
        [
          ('low = high = values[0] = to', 'low = high = values[0] = to'),
          ('low += (high = 2)', 'low += (high = 2)'),
          ('values[1] = this.low = 3', 'values[1] = this.low = 3'),
        ],
      );
    });

    test('a chain in the initializer of a for loop', () async {
      await expectReported(
        '''
int count(List<int> items) {
  int i, j;
  for (i = j = 0; i < items.length; i++) {
    j += items[i];
  }
  return j;
}
''',
        [('i = j = 0', 'i = j = 0')],
      );
    });
  });

  group('chained_assignment is silent for', () {
    test('one assignment per target, an assignment in a condition or a '
        'return, a declaration from an assignment, and a value computed '
        'from an assignment', () async {
      await expectReported('''
int? cached;

int read(int Function() load) {
  var first = 0;
  var second = 0;
  first = 1;
  second = first;
  final third = second = 4;
  first = (second = 5) + 1;
  if ((cached ??= load()) > 0) return first + third;
  return cached = 0;
}
''', []);
    });
  });
}
