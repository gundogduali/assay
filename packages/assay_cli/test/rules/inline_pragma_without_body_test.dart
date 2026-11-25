import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = InlinePragmaWithoutBody();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('inline_pragma_without_body declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and without rule parameters of its own', () {
      expect(rule.name, 'inline_pragma_without_body');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Delete the pragma');
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('inline_pragma_without_body reports', () {
    test(
      'the inlining pragma of the VM on an abstract method, at the '
      'annotation, with the message and the how-to-fix text of the rule',
      () async {
        const source = '''
abstract class Shape {
  @pragma('vm:prefer-inline')
  double area();
}
''';
        final violations = await violationsOf(rule, source);

        expect(violations, [
          isViolationOf(
            rule.name,
            rangeOfText(source, "@pragma('vm:prefer-inline')"),
          ),
        ]);
        expect(violations.single.message, rule.message);
        expect(violations.single.howToFix, rule.howToFix);
      },
    );

    test('the pragmas of the web compilers on an abstract getter and setter, '
        'and an inlining pragma on a class, a mixin, an enum, an extension, '
        'an extension type and a typedef', () async {
      await expectReported(
        '''
abstract class Shape {
  @pragma('dart2js:prefer-inline')
  double get width;
  @pragma('wasm:prefer-inline')
  set width(double value);
}

@pragma('dart2js:tryInline')
class Square {}

@pragma('vm:prefer-inline')
mixin Sized {}

@pragma('vm:prefer-inline')
enum Side { left, right }

@pragma('vm:prefer-inline')
extension on int {}

@pragma('vm:prefer-inline')
extension type Meters(int value) {}

@pragma('vm:prefer-inline')
typedef Area = double Function();
''',
        [
          (
            "@pragma('dart2js:prefer-inline')",
            "@pragma('dart2js:prefer-inline')",
          ),
          ("@pragma('wasm:prefer-inline')", "@pragma('wasm:prefer-inline')"),
          ("@pragma('dart2js:tryInline')", "@pragma('dart2js:tryInline')"),
          ("@pragma('vm:prefer-inline')", "@pragma('vm:prefer-inline')\nmixin"),
          ("@pragma('vm:prefer-inline')", "@pragma('vm:prefer-inline')\nenum"),
          (
            "@pragma('vm:prefer-inline')",
            "@pragma('vm:prefer-inline')\nextension on",
          ),
          (
            "@pragma('vm:prefer-inline')",
            "@pragma('vm:prefer-inline')\nextension type",
          ),
          (
            "@pragma('vm:prefer-inline')",
            "@pragma('vm:prefer-inline')\ntypedef",
          ),
        ],
      );
    });
  });

  group('inline_pragma_without_body is silent for', () {
    test('an inlining pragma on a method, a getter, a function, a '
        'constructor and an external function, and on a field or a '
        'variable', () async {
      await expectReported('''
class Box {
  @pragma('vm:prefer-inline')
  Box(this.size);

  @pragma('vm:prefer-inline')
  final int size;

  @pragma('vm:prefer-inline')
  int get doubled => size * 2;

  @pragma('vm:prefer-inline')
  int grow() => size + 1;
}

@pragma('vm:prefer-inline')
int twice(int value) => value * 2;

@pragma('vm:prefer-inline')
external int native(int value);

@pragma('vm:prefer-inline')
var counter = 0;
''', []);
    });

    test('another pragma on an abstract member, and a class of its own named '
        'pragma', () async {
      await expectReported('''
import 'dart:core' as core;
import 'dart:core';

class pragma {
  const pragma(this.name);
  final String name;
}

abstract class Shape {
  @pragma('vm:prefer-inline')
  double area();

  @Deprecated('vm:prefer-inline')
  double perimeter();
}

abstract class Other {
  @core.pragma('vm:entry-point')
  void run();
}
''', []);
    });
  });

  group("the fix of inline_pragma_without_body in assay's engine", () {
    test('deletes the pragma with its line, or with the space after it '
        'where something else stands on its line, and keeps the '
        'documentation comment before it', () async {
      expect(
        await fixedSource(rule, '''
abstract class Shape {
  @pragma('vm:prefer-inline')
  double area();

  @pragma('vm:prefer-inline') @Deprecated('old') double perimeter();

  /// The width of the shape.
  @pragma('vm:prefer-inline')
  double get width;
}
'''),
        '''
abstract class Shape {
  double area();

  @Deprecated('old') double perimeter();

  /// The width of the shape.
  double get width;
}
''',
      );
    });

    test('is not offered where a comment stands before the pragma', () async {
      const source = '''
abstract class Shape {
  // Kept for the subclasses.
  @pragma('vm:prefer-inline')
  double area();
}
''';
      expect(await violationsOf(rule, source), hasLength(1));
      expect(await fixedSource(rule, source), source);
    });
  });
}
