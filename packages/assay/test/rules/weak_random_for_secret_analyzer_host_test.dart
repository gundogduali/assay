import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `weak_random_for_secret`: a part of the
/// places of its own-harness tests in the `assay_cli` package. The project
/// uses the stand-in packages, which give the mock SDK the secure random
/// generator.
void main() {
  const rule = WeakRandomForSecret();
  const withPackages = ResolvedAgainst(usesFlutter: true);

  group('weak_random_for_secret in the analyzer host', () {
    test('reports a Random() in a function named for a token, at its '
        'making, a value bound to a secret name, and a generator of a final '
        'field at its first value', () async {
      const source = r'''
import 'dart:math';

String generateToken() => '${Random().nextInt(1 << 30)}';

void signUp(void Function(int) send) {
  final otp = Random(7).nextInt(900000) + 100000;
  send(otp);
}

class Nonces {
  final _random = Random();

  int createNonce() => _random.nextInt(1 << 30);
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'Random()'),
          rangeOfText(source, 'Random(7)'),
          rangeOfText(source, '_random.nextInt(1 << 30)'),
        ]),
        against: withPackages,
      );
    });

    test('is silent for Random.secure(), a value that makes no secret, one '
        'drawn in a function named for a secret that does not return it, and '
        'debug-only code', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(r'''
import 'dart:math';

import 'package:flutter/foundation.dart';

String generateToken() => '${Random.secure().nextInt(1 << 30)}';

Future<String> refreshToken(Future<String> Function() fetch) async {
  await Future<void>.delayed(Duration(milliseconds: Random().nextInt(100)));
  return fetch();
}

int delay() => Random().nextInt(500);

void prefill(void Function(String) send) {
  if (kDebugMode) send('${Random().nextInt(1 << 30)}');
  final passwordLength = 8 + Random().nextInt(8);
  send('$passwordLength');
}
''', []),
        against: withPackages,
      );
    });
  });
}
