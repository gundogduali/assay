import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = WeakRandomForSecret();

  /// The project of every test uses the stand-in packages and Flutter, for
  /// its constants of the build modes.
  const withPackages = Placed(usesFlutter: true);

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of a text not reported before it.
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Placed placed = withPackages,
  }) async {
    final seen = <String, int>{};
    expect(await violationsOf(rule, source, placed: placed), [
      for (final text in texts)
        isViolationOf(
          rule.name,
          rangeOfText(
            source,
            text,
            occurrence: seen.update(text, (n) => n + 1, ifAbsent: () => 0),
          ),
        ),
    ]);
  }

  group('weak_random_for_secret declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, with a fix and no rule parameter of its own, of the '
        'security class of a predictable random value', () {
      expect(rule.name, 'weak_random_for_secret');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix.description, 'Use Random.secure()');
      expect(rule.parameterSchema.own, isEmpty);
      expect(rule.security, const SecurityClass([338], MobileRisk.m10, 5.9));
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, 'Use Random.secure().');
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('weak_random_for_secret reports', () {
    test('a Random() in a function named for a token, at its making, with '
        'a message that names the kind of the secret', () async {
      const source = '''
import 'dart:math';

const _letters = 'abcdefghijklmnopqrstuvwxyz0123456789';

String generateToken() {
  final random = Random();
  return List.generate(
    32,
    (_) => _letters[random.nextInt(_letters.length)],
  ).join();
}
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'Random()')),
      ]);
      expect(
        violations.single.message,
        'Random() of dart:math is predictable, and this value is a token.',
      );
      expect(violations.single.fixAvailable, isTrue);
    });

    test('the functions named for a password, a nonce and a session, and a '
        'getter of an invite code', () async {
      await expectReported(
        r'''
import 'dart:math' as math;

String _randomPassword() => 'pw${math.Random().nextInt(1000000)}';

int createNonce() => math.Random(7).nextInt(1 << 30);

String sessionId() {
  final random = math.Random();
  return '${random.nextInt(1000)}-${random.nextInt(1000)}';
}

class Invites {
  String get inviteCode => math.Random().nextInt(9999).toString();
}
''',
        ['math.Random()', 'math.Random(7)', 'math.Random()', 'math.Random()'],
      );
    });

    test('a Random() in a function named for a secret that returns a text '
        'it writes the values into, a buffer or a list of letters', () async {
      await expectReported(
        '''
import 'dart:math';

const _letters = 'abcdefghijklmnopqrstuvwxyz0123456789';

String generateToken() {
  final random = Random();
  final buffer = StringBuffer();
  for (var i = 0; i < 32; i++) {
    buffer.write(_letters[random.nextInt(_letters.length)]);
  }
  return buffer.toString();
}

String createNonce() {
  final random = Random(7);
  final letters = <int>[];
  for (var i = 0; i < 16; i++) {
    letters.add(65 + random.nextInt(26));
  }
  return String.fromCharCodes(letters);
}
''',
        ['Random()', 'Random(7)'],
      );
    });

    test('a value bound to a secret name in its function: a variable, an '
        'assignment, a named argument and the value of a map entry, through '
        'the calls of the SDK that make a text of it', () async {
      await expectReported(
        r'''
import 'dart:math';

class Account {
  Account({required this.pin});

  final String pin;

  String? resetCode;
}

void signUp(void Function(int) send) {
  final otp = Random().nextInt(900000) + 100000;
  send(otp);
}

void reset(Account account) {
  account.resetCode = '${Random(7).nextInt(9999)}';
}

Account open() =>
    Account(pin: Random().nextInt(9999).toString().padLeft(4, '0'));

Map<String, String> challenge() {
  final random = Random();
  final letters = List.generate(16, (_) => 65 + random.nextInt(26));
  return {'nonce': String.fromCharCodes(letters)};
}
''',
        ['Random()', 'Random(7)', 'Random()', 'Random()'],
      );
    });

    test('a generator held by a final field or a final variable at the top '
        'level, at the first value drawn, once for each function', () async {
      await expectReported(
        r'''
import 'dart:math';

final _shared = Random();

String sessionId() => '${_shared.nextInt(1000)}${_shared.nextInt(1000)}';

class Tokens {
  final _random = Random(42);

  String next() {
    final token = _random.nextInt(1 << 30).toRadixString(16);
    return token;
  }
}
''',
        ['_shared.nextInt(1000)', '_random.nextInt(1 << 30)'],
      );
    });

    test('a variable at the top level whose name names a secret', () async {
      await expectReported(
        '''
import 'dart:math';

final installNonce = Random().nextInt(1 << 30).toString();
''',
        ['Random()'],
      );
    });
  });

  group('weak_random_for_secret is silent', () {
    test('for Random.secure()', () async {
      await expectReported(r'''
import 'dart:math';

String generateToken() => '${Random.secure().nextInt(1 << 30)}';

final _secure = Random.secure();

String password() => '${_secure.nextInt(1 << 30)}';
''', []);
    });

    test('for values that make no secret: a colour, a delay, a shuffle, the '
        'key of an item, and a name whose last word is no secret', () async {
      await expectReported('''
import 'dart:math';

class Item {
  Item({required this.key, required this.color});

  final int key;

  final int color;
}

Future<Item> pick(List<int> cards) async {
  final random = Random();
  cards.shuffle(Random());
  await Future<void>.delayed(Duration(milliseconds: random.nextInt(500)));
  final tokenCount = random.nextInt(5);
  final passwordLength = 8 + random.nextInt(8);
  return Item(
    key: random.nextInt(1000) + tokenCount + passwordLength,
    color: 0xFF000000 + random.nextInt(0xFFFFFF),
  );
}
''', []);
    });

    test('for a value drawn in a function named for a secret that does not '
        'return it, as the delay of a retry of a refresh of a token, and '
        'binds it to no secret name', () async {
      await expectReported(r'''
import 'dart:math';

Future<String> refreshToken(Future<String> Function() fetch) async {
  for (var attempt = 0; ; attempt++) {
    try {
      return await fetch();
    } on Exception {
      await Future<void>.delayed(
        Duration(milliseconds: 100 * attempt + Random().nextInt(100)),
      );
    }
  }
}

String password(String Function(int) ask) {
  final buffer = StringBuffer();
  final attempts = Random().nextInt(3);
  buffer.write(ask(attempts));
  return '$buffer';
}
''', []);
    });

    test('for a generator handed in, and for a value handed to project code '
        'first', () async {
      await expectReported(r'''
import 'dart:math';

String token(Random random) => '${random.nextInt(10)}';

String _letterOf(int index) => String.fromCharCode(65 + index);

void signUp(void Function(String) send) {
  final password = _letterOf(Random().nextInt(26));
  send(password);
}
''', []);
    });

    test('in debug-only code', () async {
      await expectReported(r'''
import 'dart:math';

import 'package:flutter/foundation.dart';

void prefill(void Function(String) send) {
  if (kDebugMode) {
    final password = '${Random().nextInt(1 << 30)}';
    send(password);
  }
  assert(() {
    send('${Random().nextInt(1 << 30)}');
    return true;
  }());
}

String generateToken() => kDebugMode ? '${Random().nextInt(9)}' : '';
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        r'''
import 'dart:math';

String generateToken() => '${Random().nextInt(1 << 30)}';
''',
        [],
        placed: const Placed(path: 'test/token_test.dart', usesFlutter: true),
      );
    });
  });

  group('the fix of weak_random_for_secret', () {
    test('writes Random.secure() for a Random() without a seed, with its '
        'prefix', () async {
      expect(
        await fixedSource(rule, r'''
import 'dart:math' as math;

String generateToken() => '${math.Random().nextInt(1 << 30)}';

String password() {
  final random = new math.Random();
  return '${random.nextInt(1 << 30)}';
}
''', placed: withPackages),
        r'''
import 'dart:math' as math;

String generateToken() => '${math.Random.secure().nextInt(1 << 30)}';

String password() {
  final random = new math.Random.secure();
  return '${random.nextInt(1 << 30)}';
}
''',
      );
    });

    test('leaves a generator with a seed and one made outside the function '
        'as they are', () async {
      const source = r'''
import 'dart:math';

final _shared = Random();

String generateToken() => '${Random(7).nextInt(1 << 30)}';

String password() => '${_shared.nextInt(1 << 30)}';
''';

      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations.map((violation) => violation.fixAvailable), [
        isFalse,
        isFalse,
      ]);
      expect(await fixedSource(rule, source, placed: withPackages), source);
    });
  });
}
