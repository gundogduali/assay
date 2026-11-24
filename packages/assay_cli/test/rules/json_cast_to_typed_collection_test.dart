import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = JsonCastToTypedCollection();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'json_cast_to_typed_collection',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('json_cast_to_typed_collection declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix', () {
      expect(rule.name, 'json_cast_to_typed_collection');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
    });

    test('the rule parameter decoders, empty by default', () {
      expect(rule.parameterSchema.own, [JsonCastToTypedCollection.decoders]);
      expect(JsonCastToTypedCollection.decoders.name, 'decoders');
      expect(JsonCastToTypedCollection.decoders.defaultValue, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('json_cast_to_typed_collection reports', () {
    test('the result of jsonDecode cast to a list of strings, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
import 'dart:convert';

List<String> tags(String text) => jsonDecode(text) as List<String>;
''');

      expect(violations, [
        reportedAt(3, 35, 'jsonDecode(text) as List<String>'),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('json.decode, a JsonDecoder, an index chain, a cast map indexed, a '
        'local variable and a map of a narrower value type', () async {
      final violations = await violationsOf(rule, '''
import 'dart:convert';

void run(String text) {
  print(json.decode(text) as Iterable<int>);
  print(const JsonDecoder().convert(text) as Map<String, String>);
  print(jsonDecode(text)['user']['tags'] as List<String>?);
  print((jsonDecode(text) as Map<String, dynamic>)['ids'] as List<int>);
  final data = jsonDecode(text) as Map<String, dynamic>;
  final user = data['user'];
  print(user['roles'] as List<Map<String, dynamic>>);
}
''');

      expect(violations, [
        reportedAt(4, 9, 'json.decode(text) as Iterable<int>'),
        reportedAt(
          5,
          9,
          'const JsonDecoder().convert(text) as Map<String, String>',
        ),
        reportedAt(6, 9, "jsonDecode(text)['user']['tags'] as List<String>?"),
        reportedAt(
          7,
          9,
          "(jsonDecode(text) as Map<String, dynamic>)['ids'] as List<int>",
        ),
        reportedAt(10, 9, "user['roles'] as List<Map<String, dynamic>>"),
      ]);
    });

    test('an index into the parameter of a fromJson', () async {
      final violations = await violationsOf(rule, '''
class Post {
  Post(this.tags);

  factory Post.fromJson(Map<String, dynamic> json) =>
      Post(json['tags'] as List<String>);

  final List<String> tags;
}
''');

      expect(violations, [reportedAt(5, 12, "json['tags'] as List<String>")]);
    });

    test('the result of a decoder that the rule parameter names', () async {
      final violations = await violationsOf(
        rule,
        '''
Object? readJson(String text) => null;

List<String> tags(String text) => readJson(text) as List<String>;
''',
        parameters: {
          'decoders': ['readJson'],
        },
      );

      expect(violations, [reportedAt(3, 35, 'readJson(text) as List<String>')]);
    });
  });

  group('json_cast_to_typed_collection does not report', () {
    test('a cast to the types that decoding gives, or to a type that is no '
        'collection', () async {
      final violations = await violationsOf(rule, '''
import 'dart:convert';

void run(String text) {
  print(jsonDecode(text) as List<dynamic>);
  print(jsonDecode(text) as List<Object?>);
  print(jsonDecode(text) as Map<String, dynamic>);
  print(jsonDecode(text) as Map<String, Object?>);
  print(jsonDecode(text) as Map<dynamic, dynamic>);
  print(jsonDecode(text)['name'] as String);
  print(jsonDecode(text)['count'] as int?);
}
''');

      expect(violations, isEmpty);
    });

    test('a map or a list that is not decoded: built by hand, read from a '
        'parameter of another function, from a method named decode of '
        'another class, or from a local variable assigned again', () async {
      final violations = await violationsOf(rule, '''
import 'dart:convert';

class Codec {
  Object? decode(String text) => <String>[text];
}

void run(String text, Map<String, Object?> values, Codec codec) {
  final Map<String, Object?> local = {'tags': <String>['a']};
  print(local['tags'] as List<String>);
  print(values['tags'] as List<String>);
  print(codec.decode(text) as List<String>);
  var data = jsonDecode(text);
  data = {'tags': <String>['a']};
  print(data['tags'] as List<String>);
}
''');

      expect(violations, isEmpty);
    });

    test('the elements of decoded JSON converted as they should be', () async {
      final violations = await violationsOf(rule, '''
import 'dart:convert';

List<String> tags(String text) {
  final data = jsonDecode(text) as Map<String, dynamic>;
  final first = List<String>.from(data['tags'] as List<dynamic>);
  final second = (data['tags'] as List<dynamic>).cast<String>();
  return [...first, ...second];
}
''');

      expect(violations, isEmpty);
    });
  });

  group("json_cast_to_typed_collection, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
import 'dart:convert';

void run(String text) {
  // The tests replace the decoder with one that types its lists.
  // ignore: json_cast_to_typed_collection
  print(jsonDecode(text) as List<String>);
  print(jsonDecode(text) as List<String>);
}
''');

      expect(violations, [
        reportedAt(7, 9, 'jsonDecode(text) as List<String>'),
      ]);
    });
  });
}
