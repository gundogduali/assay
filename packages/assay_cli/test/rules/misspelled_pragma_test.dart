import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = MisspelledPragma();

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

  group('misspelled_pragma declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'misspelled_pragma');
      expect(rule.tier, Tier.blocking);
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

  group('misspelled_pragma reports', () {
    test('a pragma with a _ for a -, at its name, with a message that names '
        'the pragma meant', () async {
      const source = '''
@pragma('vm:entry_point')
void callback() {}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, "'vm:entry_point'")),
      ]);
      expect(
        violations.single.message,
        "No Dart tool knows the pragma 'vm:entry_point', which is nearly "
        "'vm:entry-point': an unknown pragma is ignored without a word.",
      );
      expect(
        violations.single.howToFix,
        "Write 'vm:entry-point', if that was meant.",
      );
    });

    test('a letter dropped, a letter changed, two letters off in a long '
        'name, other case, and a pragma made as a constant', () async {
      await expectReported(
        '''
@pragma('vm:prefer-inlne')
int a() => 1;

@pragma('wasm:entry-pont')
int b() => 2;

@pragma('dart2js:noInlnie')
int c() => 3;

@pragma('dart2js:tryinline')
int d() => 4;

const keep = pragma('vm:entry-pint');

@keep
int e() => 5;
''',
        [
          ("'vm:prefer-inlne'", "'vm:prefer-inlne'"),
          ("'wasm:entry-pont'", "'wasm:entry-pont'"),
          ("'dart2js:noInlnie'", "'dart2js:noInlnie'"),
          ("'dart2js:tryinline'", "'dart2js:tryinline'"),
          ("'vm:entry-pint'", "'vm:entry-pint'"),
        ],
      );
    });
  });

  group('misspelled_pragma is silent for', () {
    test('the pragmas the tools know, written as they are, with options '
        'given', () async {
      await expectReported('''
@pragma('vm:entry-point', 'call')
@pragma('vm:prefer-inline')
@pragma('dart2js:tryInline')
@pragma('wasm:export', 'f')
@pragma('flutter:keep-to-string')
void a() {}
''', []);
    });

    test('a name of a pragma that is near none the tools know, as one a '
        'later toolchain may bring, a short name, and a name given as '
        'anything but one string literal', () async {
      await expectReported('''
const name = 'vm:entry_point';

@pragma('vm:new-and-unheard-of')
@pragma('my_tool:keep')
@pragma('vm:x')
@pragma(name)
@pragma('vm:' 'entry_point')
void a() {}
''', []);
    });

    test('a class of the project named pragma', () async {
      await expectReported('''
class pragma {
  const pragma(this.name);

  final String name;
}

@pragma('vm:entry_point')
void a() {}
''', []);
    });
  });
}
