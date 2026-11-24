import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = DuplicateCascadeAssignment();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'duplicate_cascade_assignment',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  /// The class the sources of the tests set up with cascades.
  const box = '''
class Box {
  int width = 0;
  int height = 0;
  List<int> items = [];
  int _depth = 0;
  int get depth => _depth;
  set depth(int value) {
    print('depth');
    _depth = value;
  }
  void reset() => width = 0;
  void pop() => items.removeLast();
}
''';

  group('duplicate_cascade_assignment declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix', () {
      expect(rule.name, 'duplicate_cascade_assignment');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the repeated section');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('duplicate_cascade_assignment reports', () {
    test('a section that sets a property to the value an earlier section '
        'set it to, with other assignments between, with the message and the '
        'how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
$box
const size = 4;

Box make(int w) => Box()
  ..width = w
  ..height = size
  ..width = w
  ..height = size;
''');

      expect(violations, [
        reportedAt(20, 3, '..width = w'),
        reportedAt(21, 3, '..height = size'),
      ]);
      expect(violations.first.message, rule.message);
      expect(violations.first.howToFix, rule.howToFix);
    });

    test('a setter written in the source as well', () async {
      final violations = await violationsOf(rule, '''
$box
Box make() => Box()..depth = 2..depth = 2;
''');

      expect(violations, [reportedAt(15, 31, '..depth = 2')]);
    });
  });

  group('duplicate_cascade_assignment does not report', () {
    test(
      'a method section repeated, such as two pops, nor an assignment '
      'repeated after a method section that can change the property',
      () async {
        final violations = await violationsOf(rule, '''
$box
Box make() => Box()
  ..pop()
  ..pop()
  ..width = 1
  ..reset()
  ..width = 1;
''');

        expect(violations, isEmpty);
      },
    );

    test('a value that a call or a getter gives, which can be another one '
        'the second time, and a collection created anew', () async {
      final violations = await violationsOf(rule, '''
$box
int next() => 1;

Box make(Box other) => Box()
  ..width = next()
  ..width = next()
  ..height = other.depth
  ..height = other.depth
  ..items = []
  ..items = [];
''');

      expect(violations, isEmpty);
    });

    test('an assignment that sets the property back after another value, '
        'and a compound assignment', () async {
      final violations = await violationsOf(rule, '''
$box
Box make() => Box()
  ..width = 1
  ..width = 2
  ..width = 1
  ..height += 1
  ..height += 1;
''');

      expect(violations, isEmpty);
    });

    test('two cascades that each set the property once', () async {
      final violations = await violationsOf(rule, '''
$box
List<Box> make() => [Box()..width = 1, Box()..width = 1];
''');

      expect(violations, isEmpty);
    });
  });

  group("duplicate_cascade_assignment, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
$box
Box make() => Box()
  ..width = 1
  // The second write is what the test of the setter counts.
  // ignore: duplicate_cascade_assignment
  ..width = 1
  ..height = 1
  ..height = 1;
''');

      expect(violations, [reportedAt(21, 3, '..height = 1')]);
    });
  });

  group("the fix of duplicate_cascade_assignment in assay's engine", () {
    test('deletes the repeated section where the property is a field, and '
        'is not available where a setter written in the source runs', () async {
      const source =
          '''
$box
Box make() => Box()
  ..width = 1
  ..width = 1
  ..depth = 2
  ..depth = 2;
''';
      final violations = await violationsOf(rule, source);

      expect(violations.map((violation) => violation.fixAvailable), [
        isTrue,
        isFalse,
      ]);
      expect(await fixedSource(rule, source), '''
$box
Box make() => Box()
  ..width = 1
  ..depth = 2
  ..depth = 2;
''');
    });
  });
}
