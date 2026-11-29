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

    test('a private static field of a class, a mixin, an enum, an extension '
        'and an extension type', () async {
      await expectReported(
        '''
class Registry {
  static int? _count;

  static int read() => _count ?? 0;
}

mixin Counting {
  static String? _label;

  String label() => _label ?? 'none';
}

enum Mode {
  light;

  static Mode? _current;

  static Mode get current => _current ?? light;
}

extension Parsing on String {
  static int? _parsed;

  int parsed() => _parsed ?? 0;
}

extension type Id(int value) {
  static int? _next;

  static int next() => _next ?? 0;
}

class Kinds {
  static int? _shared;
}

int? sharedOf() => Kinds._shared;
''',
        ['_count', '_label', '_current', '_parsed', '_next', '_shared'],
      );
    });

    test(
      'a static field with a public name of a private class and of an '
      'extension without a name, which only their library can name',
      () async {
        await expectReported(
          '''
class _Settings {
  static String? theme;

  static String themeOrDefault() => theme ?? 'light';
}

extension on int {
  static int? cached;

  int orCached() => cached ?? this;
}

String themeOf() => _Settings.theme ?? 'light';
''',
          ['theme', 'cached'],
        );
      },
    );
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
        'a field with an initializer, a late field, a public field and an '
        'abstract one', () async {
      await expectReported('''
abstract class Kinds {
  int? _unread;
  int? _initial = null;
  late int _later;
  int? open;
  abstract int? _abstract;

  int sum() => (_initial ?? 0) + _later + (open ?? 0) + (_abstract ?? 0);
}
''', []);
    });

    test('a private static field assigned by its bare name, on its class, by '
        'an increment or in a part, one that is not read, one with an '
        'initializer, a late one and an external one', () async {
      await expectReported(
        '''
part 'setter.dart';

class Shared {
  static int? _bare;
  static int? _onClass;
  static int? _stepped;
  static int? _inPart;
  static int? _unread;
  static int? _initial = null;
  static late int _later;
  external static int? _external;

  static void start() => _bare = 0;

  static void step() => _stepped = (_stepped ?? 0) + 1;

  static int sum() =>
      (_bare ?? 0) + (_onClass ?? 0) + (_stepped ?? 0) + (_inPart ?? 0) +
      (_initial ?? 0) + _later + (_external ?? 0);
}

void fill() => Shared._onClass = 1;
''',
        [],
        placed: const Placed(
          beside: {
            'lib/setter.dart': '''
part of 'source.dart';

void fillInPart() => Shared._inPart = 2;
''',
          },
        ),
      );
    });

    test('a field with a public name that another library can reach: a '
        'static field of a public class, an instance field of a private '
        'class, and a static field of a private class that a public type '
        'alias names; and one that its library assigns', () async {
      await expectReported('''
class Settings {
  static String? locale;

  static String localeOrDefault() => locale ?? 'en';
}

class _Cache {
  int? hits;

  int hitsOrZero() => hits ?? 0;
}

class _Options {
  static bool? verbose;

  static bool get isVerbose => verbose ?? false;
}

typedef Options = _Options;

class _Flags {
  static bool? debug;

  static void enable() => debug = true;

  static bool get isDebug => debug ?? false;
}

int hitsOf() => _Cache().hitsOrZero();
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
