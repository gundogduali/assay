import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = JsonNumberCastToDouble();

  /// Asserts that the rule reports [source], under [parameters], exactly at
  /// [texts], each the first appearance of its text.
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Map<String, Object?> parameters = const {},
  }) async {
    expect(await violationsOf(rule, source, parameters: parameters), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('json_number_cast_to_double declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, with a fix', () {
      expect(rule.name, 'json_number_cast_to_double');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, "Cast to 'num' and call 'toDouble'");
    });

    test('the rule parameter decoders of json_cast_to_typed_collection, '
        'empty by default', () {
      expect(rule.parameterSchema.own, [JsonNumberCastToDouble.decoders]);
      expect(
        JsonNumberCastToDouble.decoders,
        same(JsonCastToTypedCollection.decoders),
      );
      expect(JsonNumberCastToDouble.decoders.name, 'decoders');
      expect(JsonNumberCastToDouble.decoders.defaultValue, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('json_number_cast_to_double reports', () {
    test('an index into the parameter of a fromJson cast to double, with '
        'the message and the how-to-fix text of the rule', () async {
      const source = '''
class Price {
  Price(this.amount);

  factory Price.fromJson(Map<String, dynamic> json) =>
      Price(json['amount'] as double);

  final double amount;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, "json['amount'] as double"),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('jsonDecode, an index chain, a nullable cast, a local variable and '
        'a cast map indexed', () async {
      await expectReported(
        '''
import 'dart:convert';

void run(String text) {
  print(jsonDecode(text) as double);
  print(jsonDecode(text)['order']['total'] as double?);
  final data = jsonDecode(text) as Map<String, dynamic>;
  print(data['rate'] as double);
  print((json.decode(text) as Map<String, dynamic>)['tax'] as double);
}
''',
        [
          'jsonDecode(text) as double',
          "jsonDecode(text)['order']['total'] as double?",
          "data['rate'] as double",
          "(json.decode(text) as Map<String, dynamic>)['tax'] as double",
        ],
      );
    });

    test('the result of a decoder that the rule parameter names', () async {
      await expectReported(
        '''
Object? readJson(String text) => null;

double rate(String text) => readJson(text) as double;
''',
        ['readJson(text) as double'],
        parameters: {
          'decoders': ['readJson'],
        },
      );
    });

    test('a cast whose value was tested before, where the test is of '
        'another value, of another type, or does not guard the cast', () async {
      const source = '''
import 'dart:convert';

double rate(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  final fee = data['other'] is double ? data['fee'] as double : 0.0;
  final tax = data['tax'] is String ? 0.0 : data['tax'] as double;
  final tip = data['tip'] is double ? 0.0 : data['tip'] as double;
  if (data['base'] is! double) print('no base');
  return (data['base'] as double) + fee + tax + tip;
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(rule.name, rangeOfText(source, "data['fee'] as double")),
        isViolationOf(rule.name, rangeOfText(source, "data['tax'] as double")),
        isViolationOf(rule.name, rangeOfText(source, "data['tip'] as double")),
        isViolationOf(rule.name, rangeOfText(source, "data['base'] as double")),
      ]);
    });
  });

  group('json_number_cast_to_double does not report', () {
    test('a cast of decoded JSON to num, int, Object or a string', () async {
      await expectReported('''
import 'dart:convert';

void run(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  print(data['a'] as num);
  print(data['b'] as int);
  print(data['c'] as Object);
  print(data['d'] as num?);
  print(data['e'] as String);
}
''', []);
    });

    test('a cast to double of a value that is not decoded JSON: a map built '
        'by hand, a parameter of another function, or a local variable '
        'assigned again', () async {
      await expectReported('''
import 'dart:convert';

void run(String text, Map<String, Object?> values) {
  final Map<String, Object?> local = {'rate': 1.5};
  print(local['rate'] as double);
  print(values['rate'] as double);
  var data = jsonDecode(text);
  data = {'rate': 1.5};
  print(data['rate'] as double);
}
''', []);
    });

    test('a cast of a value tested to be a double before: in the then-part '
        'of an if or a conditional, on the right of &&, in the else-part '
        'of is! double, and after an early exit', () async {
      await expectReported('''
import 'dart:convert';

double rate(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  if (data['rate'] is double) {
    print(data['rate'] as double);
  }
  final fee = data['fee'] is double ? data['fee'] as double : 0.0;
  final ok = data['tax'] is double && (data['tax'] as double) > 0;
  if (data['tip'] is! double) {
    print('no tip');
  } else {
    print(data['tip'] as double);
  }
  if (data['base'] is! double) return 0;
  return (data['base'] as double) + fee + (ok ? 1 : 0);
}

double total(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  if (data['sum'] is! double) throw const FormatException('no sum');
  return data['sum'] as double;
}
''', []);
    });
  });

  group("the fix of json_number_cast_to_double in assay's engine", () {
    test('casts to num and converts, keeping a nullable cast null-aware, '
        'and drops the parentheses around the cast it replaces', () async {
      expect(
        await fixedSource(rule, '''
import 'dart:convert';

double total(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  final rate = data['rate'] as double;
  final tax = data['tax'] as double?;
  return (data['net'] as double).abs() + rate + (tax ?? 0);
}
'''),
        '''
import 'dart:convert';

double total(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  final rate = (data['rate'] as num).toDouble();
  final tax = (data['tax'] as num?)?.toDouble();
  return (data['net'] as num).toDouble().abs() + rate + (tax ?? 0);
}
''',
      );
    });

    test('keeps the parentheses around a nullable cast that a selector or '
        'a ! follows, which end the null-aware chain', () async {
      expect(
        await fixedSource(rule, '''
import 'dart:convert';

double rate(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  return (data['rate'] as double?)!;
}
'''),
        '''
import 'dart:convert';

double rate(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  return ((data['rate'] as num?)?.toDouble())!;
}
''',
      );
    });
  });

  group("json_number_cast_to_double, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
import 'dart:convert';

void run(String text) {
  // The service writes every rate with a fraction.
  // ignore: json_number_cast_to_double
  print(jsonDecode(text) as double);
  print(jsonDecode(text) as double);
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'jsonDecode(text) as double', occurrence: 1),
        ),
      ]);
    });
  });
}
