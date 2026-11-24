import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = NullableToString();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'nullable_to_string',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('nullable_to_string declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and with the rule parameter logging_calls, which '
        'names no call by default', () {
      expect(rule.name, 'nullable_to_string');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, [NullableToString.loggingCalls]);
      expect(NullableToString.loggingCalls.defaultValue, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('nullable_to_string reports', () {
    test('an interpolated nullable value, with the message and the '
        'how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, r'''
String greeting(String? name) => 'Hello, $name';
''');

      expect(violations, [reportedAt(1, 43, 'name')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('toString() of a nullable value, a nullable value in braces, a '
        'nullable value of a map and of a nullable class with its own '
        'toString', () async {
      final violations = await violationsOf(rule, r'''
class Named {
  @override
  String toString() => 'Named';
}

String path(int? id, Map<String, int> counts, Named? named) {
  final text = id.toString();
  return '/items/$text/${counts['a']}/$named';
}
''');

      expect(violations, [
        reportedAt(7, 16, 'id.toString()'),
        reportedAt(8, 26, "counts['a']"),
        reportedAt(8, 40, 'named'),
      ]);
    });
  });

  group('nullable_to_string does not report', () {
    test('an argument of print, of log of dart:developer, of a method of a '
        'logger and of a call that logging_calls names', () async {
      final violations = await violationsOf(
        rule,
        r'''
import 'dart:developer';

class AppLogger {
  void info(String message) {}
}

void track(String event) {}

void run(int? id, AppLogger logger) {
  print('Loaded $id');
  log('Loaded ${id.toString()}');
  logger.info('Loaded $id');
  track('loaded $id');
}
''',
        parameters: {
          'logging_calls': ['track'],
        },
      );

      expect(violations, isEmpty);
    });

    test('an assert, a throw, an argument of the constructor of an '
        'exception or an error, and a toString', () async {
      final violations = await violationsOf(rule, r'''
class Lookup implements Exception {
  Lookup(this.message);

  final String message;
}

class Item {
  Item(this.id);

  final int? id;

  @override
  String toString() => 'Item($id)';
}

void run(int? id) {
  assert(id != 0, 'id is $id');
  if (id == 1) throw 'no item $id';
  if (id == 2) throw Lookup('no item $id');
  if (id == 3) throw StateError('no item ${id.toString()}');
}
''');

      expect(violations, isEmpty);
    });

    test('a value that is not nullable, a value of dynamic, a call of '
        'toString with ?., and a nullable future or stream, which '
        'stringified_async_value reports', () async {
      final violations = await violationsOf(rule, r'''
String run(int id, dynamic raw, int? maybe, Stream<int>? counts) {
  final promoted = maybe ?? 0;
  final shown = maybe?.toString();
  return '$id $raw ${shown ?? '-'} $promoted $counts';
}
''');

      expect(violations, isEmpty);
    });
    test('a field that a null test before it guards, which the test does '
        'not promote, a member of the class of an exception, a value of '
        'Object?, and a group of a match, also read with ?.', () async {
      final violations = await violationsOf(rule, r'''
class Item {
  Item(this.price, this.currency);

  final double? price;

  final String? currency;

  String get shown => price != null ? '$price' : '';

  String get label {
    if (currency == null) return '';
    return 'In $currency';
  }
}

class Lookup implements Exception {
  Lookup(this.key);

  final String? key;

  String get message => 'No value for $key';
}

String run(Object? raw, RegExpMatch match) =>
    '$raw ${match[1]} ${match.group(2)} ${match.group(1)?.toLowerCase()}';
''');

      expect(violations, isEmpty);
    });

    test('a field whose null test is broken by an await before it', () async {
      final violations = await violationsOf(rule, r'''
class Item {
  String? name;

  Future<String> label(Future<void> Function() reload) async {
    if (name == null) return '';
    await reload();
    return 'Item $name';
  }
}
''');

      expect(violations, [reportedAt(7, 19, 'name')]);
    });
  });

  group("nullable_to_string, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, r'''
String run(int? first, int? second) {
  // The report shows a missing value as null on purpose.
  // ignore: nullable_to_string
  final one = '$first';
  return '$one $second';
}
''');

      expect(violations, [reportedAt(5, 17, 'second')]);
    });
  });
}
