import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = EnumValueByIndex();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'enum_value_by_index',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('enum_value_by_index declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'enum_value_by_index');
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

  group('enum_value_by_index reports', () {
    test('a value read by an index from decoded data, with the message and '
        'the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
enum Status { open, closed }

Status read(Map<String, Object?> json) => Status.values[json['status'] as int];
''');

      expect(violations, [
        reportedAt(3, 43, "Status.values[json['status'] as int]"),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an index from a call, from a parameter of a named function, from '
        'a field, with elementAt, and values read inside the enum', () async {
      final violations = await violationsOf(rule, '''
enum Status {
  open,
  closed;

  static Status of(int stored) => values[stored];
}

int? storedNumber() => 1;

class Settings {
  int stored = 0;

  Status get status => Status.values[stored];
}

void run(int code) {
  print(Status.values[storedNumber()!]);
  print(Status.values[code]);
  print(Status.values.elementAt(code));
}
''');

      expect(violations, [
        reportedAt(5, 35, 'values[stored]'),
        reportedAt(13, 24, 'Status.values[stored]'),
        reportedAt(17, 9, 'Status.values[storedNumber()!]'),
        reportedAt(18, 9, 'Status.values[code]'),
        reportedAt(19, 9, 'Status.values.elementAt(code)'),
      ]);
    });
  });

  group('enum_value_by_index does not report', () {
    test('a literal index, the variable of a for loop and of a for in a '
        'list literal, a parameter of a '
        'function literal, and an index that reads a name ending in '
        'index', () async {
      final violations = await violationsOf(rule, '''
enum Mode { light, dark, system }

class Tabs {
  int index = 0;
  int selectedIndex = 0;
}

void run(Mode mode, Tabs tabs) {
  print(Mode.values[0]);
  for (var i = 0; i < Mode.values.length; i++) {
    print(Mode.values[i]);
  }
  for (final i in [0, 1]) {
    print(Mode.values[i]);
  }
  print([for (var i = 0; i < Mode.values.length; i++) Mode.values[i].name]);
  print(List.generate(Mode.values.length, (i) => Mode.values[i]));
  print(Mode.values[(mode.index + 1) % Mode.values.length]);
  print(Mode.values[tabs.index]);
  print(Mode.values[tabs.selectedIndex]);
}
''');

      expect(violations, isEmpty);
    });

    test('an index into a list that is not the values of an enum, and a '
        'static values of a class', () async {
      final violations = await violationsOf(rule, '''
enum Mode { light, dark }

class Palette {
  static const values = [1, 2];
}

void run(int code, List<Mode> modes) {
  print(modes[code]);
  print(Palette.values[code]);
  print(Mode.values.byName('dark'));
}
''');

      expect(violations, isEmpty);
    });
  });

  group("enum_value_by_index, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
enum Mode { light, dark }

void run(int code) {
  // The codes come from a table that follows the declaration.
  // ignore: enum_value_by_index
  print(Mode.values[code]);
  print(Mode.values[code]);
}
''');

      expect(violations, [reportedAt(7, 9, 'Mode.values[code]')]);
    });
  });
}
