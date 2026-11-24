import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = PrivateFieldNeverAssigned();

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

  group('private_field_never_assigned declares', () {
    test(
      'that it is an advisory Dart rule whose lowest preset is '
      'recommended, without a fix and without rule parameters of its own',
      () {
        expect(rule.name, 'private_field_never_assigned');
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

  group('private_field_never_assigned reports', () {
    test('a private field that nothing assigns and that is read, at its '
        'name, with the message and the how-to-fix text of the rule', () async {
      const source = '''
class Holder {
  int? _never;

  int total() => _never ?? 0;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, '_never')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a field of a mixin, one of a declaration of several, and one read '
        'only in a part of the library', () async {
      await expectReported(
        '''
part 'reader.dart';

mixin Tagged {
  String? _tag;

  String label() => _tag ?? 'none';
}

class Pair {
  int? _left, _right = 0;

  int sum() => (_left ?? 0) + (_right ?? 0);
}

class Box {
  Object? _content;
}
''',
        ['_tag', '_left', '_content'],
        placed: const Placed(
          beside: {
            'lib/reader.dart': '''
part of 'source.dart';

Object? contentOf(Box box) => box._content;
''',
          },
        ),
      );
    });
  });

  group('private_field_never_assigned is silent for', () {
    test('a field assigned in a method, in a cascade, by an increment, by a '
        'compound assignment, and through another object', () async {
      await expectReported(r'''
class Counter {
  int? _count;
  String? _name;
  int? _steps;
  int? _total;
  Counter? _other;

  void start() => _count = 0;
  void name() => this.._name = 'n';
  void step() => _steps = (_steps ?? 0) + 1;
  void add(int value) => _total ??= value;
  void link(Counter other) => other._other = this;

  String show() => '$_count $_name $_steps $_total ${_other?._count}';
}
''', []);
    });

    test('a field given its value by a constructor: a field formal '
        'parameter, a field initializer, and a constructor body', () async {
      await expectReported('''
class Made {
  Made(this._a, int? b) : _b = b {
    _c = 3;
  }

  int? _a;
  int? _b;
  int? _c;

  int sum() => (_a ?? 0) + (_b ?? 0) + (_c ?? 0);
}
''', []);
    });

    test('a field that a top-level function or an extension of the library '
        'assigns, and one that a part or a generated part assigns', () async {
      await expectReported(
        '''
part 'source.g.dart';
part 'setters.dart';

class Model {
  int? _a;
  int? _b;
  int? _c;
  int? _d;

  int sum() => (_a ?? 0) + (_b ?? 0) + (_c ?? 0) + (_d ?? 0);
}

void reset(Model model) => model._a = 0;

extension on Model {
  void fill() => _b = 1;
}
''',
        [],
        placed: const Placed(
          beside: {
            'lib/source.g.dart': r'''
part of 'source.dart';

Model _$ModelFromJson(Map<String, Object?> json) => Model().._c = 2;
''',
            'lib/setters.dart': '''
part of 'source.dart';

void setD(Model model) {
  model._d = 4;
}
''',
          },
        ),
      );
    });

    test("a field that is not read, which is the analyzer's unused_field, "
        'a field with an initializer, a late field, a static field, a public '
        'field and an abstract one', () async {
      await expectReported('''
abstract class Kinds {
  int? _unread;
  int? _initial = null;
  late int _later;
  static int? _shared;
  int? open;
  abstract int? _abstract;

  int sum() =>
      (_initial ?? 0) + _later + (_shared ?? 0) + (open ?? 0) +
      (_abstract ?? 0);
}
''', []);
    });

    test('a field of a class that declares noSuchMethod', () async {
      await expectReported('''
class Dynamic {
  int? _value;

  int read() => _value ?? 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
''', []);
    });
  });
}
