import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = SuperCallWrittenOut();

  /// The superclass of the sources below.
  const base = '''
class Base {
  Base([this.size = 0]);
  Base.empty() : size = 0;

  final int size;

  void save() {}
}
''';

  /// Asserts that the rule reports [body], placed after [base], exactly
  /// at the [occurrences] of `super()`, counted from the first.
  Future<void> expectReported(String body, List<int> occurrences) async {
    final source = '$base\n$body';
    expect(await violationsOf(rule, source), [
      for (final occurrence in occurrences)
        isViolationOf(
          rule.name,
          rangeOfText(source, 'super()', occurrence: occurrence),
        ),
    ]);
  }

  group('super_call_written_out declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'super_call_written_out');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the super() call');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('super_call_written_out reports', () {
    test('super() as the only initializer, at the call, with the message and '
        'the how-to-fix text of the rule', () async {
      const source = '''
class Plain {
  Plain() : super();
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'super()')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('super() after other initializers, in a constant constructor and in '
        'a constructor with a body', () async {
      await expectReported(
        '''
class Child extends Base {
  Child(this.name) : assert(name != ''), super();
  Child.named() : name = 'named', super() {
    print(name);
  }

  final String name;
}

class Fixed {
  const Fixed() : super();
}
''',
        [0, 1, 2],
      );
    });
  });

  group('super_call_written_out is silent for', () {
    test('super with arguments, also where they equal the default, and super '
        'of a named constructor', () async {
      await expectReported('''
class Child extends Base {
  Child() : super(0);
  Child.big() : super(10);
  Child.empty() : super.empty();
}
''', []);
    });

    test(
      'a call of a member through super, which the class may hide',
      () async {
        await expectReported('''
class Child extends Base {
  void store() => super.save();
}
''', []);
      },
    );
  });

  group("the fix of super_call_written_out in assay's engine", () {
    test('deletes the call with the colon or the comma before it', () async {
      expect(
        await fixedSource(rule, '''
$base
class Child extends Base {
  Child(this.name) : assert(name != ''), super();
  Child.plain() : name = '', super() {
    print(name);
  }
  Child.alone(this.name) : super();

  final String name;
}
'''),
        '''
$base
class Child extends Base {
  Child(this.name) : assert(name != '');
  Child.plain() : name = '' {
    print(name);
  }
  Child.alone(this.name);

  final String name;
}
''',
      );
    });

    test('is not offered where a comment stands in what it deletes', () async {
      const source = '''
class Plain {
  Plain() : /* the root */ super();
}
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
