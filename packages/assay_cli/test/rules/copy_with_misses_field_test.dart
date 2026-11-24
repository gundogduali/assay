import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = CopyWithMissesField();

  /// Asserts that the rule reports [source], placed as [placed] says,
  /// exactly at each text of [names] inside the first appearance of the
  /// text it is paired with.
  Future<void> expectReported(
    String source,
    List<(String, String)> names, {
    Placed placed = const Placed(),
  }) async {
    expect(await violationsOf(rule, source, placed: placed), [
      for (final (name, inside) in names)
        isViolationOf(rule.name, rangeOfText(source, name, inside: inside)),
    ]);
  }

  group('copy_with_misses_field declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'copy_with_misses_field');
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

  group('copy_with_misses_field reports', () {
    test('a creation that leaves out an optional named field parameter, at '
        'the constructor name, with the message and the how-to-fix text of '
        'the rule', () async {
      const source = '''
class Item {
  const Item({required this.id, this.label, this.count = 0});

  final int id;
  final String? label;
  final int count;

  Item copyWith({String? label}) => Item(id: id, label: label ?? this.label);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'Item', inside: 'Item(id: id, label'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an optional positional parameter left out, a named constructor, a '
        'super parameter, a parameter taken but not passed on, and a '
        'copyWith of an extension', () async {
      await expectReported(
        '''
class Base {
  const Base({this.tag});

  final String? tag;
}

class Point extends Base {
  const Point(this.x, [this.y = 0]) : super();
  const Point.tagged(this.x, this.y, {super.tag});

  final int x;
  final int y;

  Point copyWith({int? x}) => Point(x ?? this.x);
}

class Label extends Base {
  const Label.of({super.tag, this.text = ''});

  final String text;

  Label copyWith({String? text, String? tag}) => Label.of(text: text ?? this.text);
}

class Size {
  const Size({this.width = 0, this.height = 0});

  final int width;
  final int height;
}

extension Copies on Size {
  Size copyWith({int? width}) => Size(width: width ?? this.width);
}
''',
        [
          ('Point', 'Point(x ?? this.x)'),
          ('Label.of', 'Label.of(text: text'),
          ('Size', 'Size(width: width ?? this.width)'),
        ],
      );
    });
  });

  group('copy_with_misses_field is silent for', () {
    test('a copyWith that passes every parameter, one that passes a field on '
        'without taking it, and one of required parameters only', () async {
      await expectReported('''
class User {
  const User({required this.id, this.name, this.age = 0});

  final int id;
  final String? name;
  final int age;

  User copyWith({String? name, int? age}) =>
      User(id: id, name: name ?? this.name, age: age ?? this.age);
}

class Tag {
  const Tag({required this.id, required this.text});

  final int id;
  final String text;

  Tag copyWith({String? text}) => Tag(id: id, text: text ?? this.text);
}
''', []);
    });

    test(
      'a parameter that stores no field, and a factory constructor',
      () async {
        await expectReported('''
class Range {
  Range({int? start, this.end = 10}) : start = start ?? 0;

  factory Range.empty({int end = 0}) => Range(end: end);

  final int start;
  final int end;

  Range copyWith({int? end}) => Range(end: end ?? this.end);

  Range resize() => Range.empty();
}
''', []);
      },
    );

    test('a copyWith that creates no object of its class, two of them, a '
        'static copyWith and a method of another name', () async {
      await expectReported('''
class Box {
  const Box({this.size = 0, this.color = 0});

  final int size;
  final int color;

  Box copyWith({int? size}) => _copy(size: size);

  Box _copy({int? size}) => Box(size: size ?? this.size, color: color);

  Box get copyWithBoth =>
      size > 0 ? Box(size: size) : Box(color: color);

  static Box fresh() => Box(size: 1);

  Box grow() => Box(size: size + 1);
}

class Pair {
  const Pair({this.left = 0, this.right = 0});

  final int left;
  final int right;

  Pair copyWith({int? left}) =>
      left == null ? Pair(right: right) : Pair(left: left);
}
''', []);
    });

    test('the key of a Flutter widget, and a deprecated parameter', () async {
      await expectReported(
        '''
import 'package:flutter/widgets.dart';

class Badge extends StatelessWidget {
  const Badge({
    super.key,
    this.label = '',
    @Deprecated('Use label') this.text = '',
  });

  final String label;
  final String text;

  Badge copyWith({String? label}) => Badge(label: label ?? this.label);

  @override
  Widget build(BuildContext context) => Text(label);
}
''',
        [],
        placed: const Placed(usesFlutter: true),
      );
    });

    test('the copyWith that a generated part declares for a class', () async {
      await expectReported(
        r'''
part 'source.freezed.dart';

class Note with _$Note {
  const Note();
}
''',
        [],
        placed: const Placed(
          beside: {
            'lib/source.freezed.dart': r'''
part of 'source.dart';

mixin _$Note {
  Note copyWith() => const Note();
}
''',
          },
        ),
      );
    });
  });
}
