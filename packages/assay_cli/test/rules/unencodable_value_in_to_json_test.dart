import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = UnencodableValueInToJson();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'unencodable_value_in_to_json',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  group('unencodable_value_in_to_json declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'unencodable_value_in_to_json');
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

  group('unencodable_value_in_to_json reports', () {
    test('a DateTime in the map a toJson returns, with the message and the '
        'how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
class Event {
  Event(this.at);

  final DateTime at;

  Map<String, Object?> toJson() => {'at': at};
}
''');

      expect(violations, [reportedAt(6, 43, 'at')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a Duration, a Set, an enum value, a lazy map, a map of int keys, '
        'a list of DateTime, and values in nested literals, under an if and '
        'in a returned block', () async {
      final violations = await violationsOf(rule, '''
enum Kind { a, b }

class Event {
  Event(this.took, this.tags, this.kind, this.days, this.byId, this.at);

  final Duration took;
  final Set<String> tags;
  final Kind kind;
  final List<DateTime> days;
  final Map<int, String> byId;
  final DateTime? at;

  Map<String, Object?> toJson() {
    return {
      'took': took,
      'tags': tags,
      'kind': kind,
      'names': tags.map((tag) => tag.toUpperCase()),
      'days': days,
      'byId': byId,
      'meta': {'at': at},
      'list': [took],
      if (at != null) 'when': at,
    };
  }
}
''');

      expect(violations, [
        reportedAt(15, 15, 'took'),
        reportedAt(16, 15, 'tags'),
        reportedAt(17, 15, 'kind'),
        reportedAt(18, 16, 'tags.map((tag) => tag.toUpperCase())'),
        reportedAt(19, 15, 'days'),
        reportedAt(20, 15, 'byId'),
        reportedAt(21, 22, 'at'),
        reportedAt(22, 16, 'took'),
        reportedAt(23, 31, 'at'),
      ]);
    });
  });

  group('unencodable_value_in_to_json does not report', () {
    test('values JSON holds: converted dates, lists, string-keyed maps, an '
        'enum with a toJson of its own, an object with a toJson, a map of '
        'type-variable keys and dynamic values', () async {
      final violations = await violationsOf(rule, '''
enum Kind {
  a;

  String toJson() => name;
}

class Part {
  Map<String, Object?> toJson() => {};
}

class Event<K> {
  Event(this.at, this.tags, this.kind, this.part, this.byKey, this.extra);

  final DateTime at;
  final Set<String> tags;
  final Kind kind;
  final Part part;
  final Map<K, String> byKey;
  final dynamic extra;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'tags': tags.toList(),
    'names': tags.map((tag) => tag.toUpperCase()).toList(),
    'kind': kind,
    'part': part,
    'byKey': byKey,
    'extra': extra,
    'nested': {'count': 1},
  };
}
''');

      expect(violations, isEmpty);
    });

    test('a map that is not what toJson returns: of another method, of a '
        'static toJson, or of a function inside toJson', () async {
      final violations = await violationsOf(rule, r'''
class Event {
  Event(this.at);

  final DateTime at;

  Map<String, Object?> toMap() => {'at': at};

  static Map<String, Object?> toJson(DateTime at) => {'at': at};

  Map<String, Object?> toJsonLater() => {};

  String toJsonText() {
    Map<String, Object?> inner() => {'at': at};
    return '${inner().length}';
  }
}
''');

      expect(violations, isEmpty);
    });

    test('a library that imports a store which takes such values', () async {
      final violations = await violationsOf(rule, '''
import 'package:cloud_firestore/cloud_firestore.dart';

class Event {
  Event(this.at, this.stamp);

  final DateTime at;
  final Timestamp stamp;

  Map<String, Object?> toJson() => {'at': at, 'stamp': stamp};
}
''', placed: const Placed(usesFlutter: true));

      expect(violations, isEmpty);
    });

    test('a class that the annotation of a generator of JSON code '
        'marks', () async {
      final violations = await violationsOf(rule, '''
import 'package:json_annotation/json_annotation.dart';

@JsonSerializable()
class Event {
  Event(this.at);

  final DateTime at;

  Map<String, Object?> toJson() => {'at': at};
}
''', placed: const Placed(usesFlutter: true));

      expect(violations, isEmpty);
    });
  });

  group("unencodable_value_in_to_json, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      final violations = await violationsOf(rule, '''
class Event {
  Event(this.at);

  final DateTime at;

  Map<String, Object?> toJson() => {
    // The encoder of this app is given a toEncodable for dates.
    // ignore: unencodable_value_in_to_json
    'at': at,
    'again': at,
  };
}
''');

      expect(violations, [reportedAt(10, 14, 'at')]);
    });
  });
}
