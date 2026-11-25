import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = FutureAwaitedTooLate();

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

  const loaders = '''
Future<int> loadA() async => 1;
Future<int> loadB() async => 2;
''';

  group('future_awaited_too_late declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'future_awaited_too_late');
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

  group('future_awaited_too_late reports', () {
    test('a future started into a local and awaited after another await, at '
        'the name of the local, with the message and the how-to-fix text of '
        'the rule', () async {
      const source =
          '''
$loaders
Future<int> both() async {
  final a = loadA();
  final b = await loadB();
  return b + await a;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'a', inside: 'a = loadA')),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('an await in a branch, in a loop, an await for, a creation of a '
        'future, a then without a handler, and an await of the local in '
        'parentheses', () async {
      await expectReported(
        '''
$loaders
Future<int> many(bool slow, Stream<int> ticks) async {
  final a = loadA();
  if (slow) await loadB();
  final first = await (a);
  final c = Future<int>.delayed(Duration.zero, () => 3);
  for (var i = 0; i < 2; i++) {
    await loadB();
  }
  final second = await c;
  final d = loadA().then((value) => value + 1);
  await for (final _ in ticks) {}
  return first + second + await d;
}
''',
        [('a', 'a = loadA'), ('c', 'c = Future'), ('d', 'd = loadA')],
      );
    });
  });

  group('future_awaited_too_late is silent for', () {
    test('a future awaited before any other await, awaited together, and '
        'one whose error is handled where it is made', () async {
      await expectReported('''
import 'dart:async';

$loaders
Future<int> fine() async {
  final a = loadA();
  final first = await a;
  final b = loadA();
  final c = loadB();
  final (x, y) = await (b, c).wait;
  final d = loadA();
  final e = loadB();
  final all = await Future.wait([d, e]);
  final f = loadA().catchError((Object _) => 0);
  final g = loadA().then((v) => v, onError: (Object _) => 0);
  await loadB();
  return first + x + y + all.length + await f + await g;
}
''', []);
    });

    test('a first use other than an await, a use in a closure, an await only '
        'in a closure, a future that is no call, one that cannot fail, and '
        'a function that is not async', () async {
      await expectReported('''
import 'dart:async';

$loaders
final Future<int> cached = loadA();

Future<int> other(Future<int> given) async {
  final a = loadA();
  unawaited(a);
  await loadB();
  final b = loadA();
  void later() => b.ignore();
  await loadB();
  later();
  final d = cached;
  final e = given;
  final f = Future<int>.value(1);
  await loadB();
  return await d + await e + await f;
}

Future<int> closureOnly() async {
  final c = loadA();
  final wait = () async => await loadB();
  return await c + await wait();
}

Future<int> plain() {
  final a = loadA();
  return a;
}
''', []);
    });
  });
}
