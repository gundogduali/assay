import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `secret_in_log`: a part of the places of its
/// own-harness tests in the `assay_cli` package. The project uses the
/// stand-in packages, Flutter's `debugPrint` among them.
void main() {
  const rule = SecretInLog();
  const withPackages = ResolvedAgainst(usesFlutter: true);

  group('secret_in_log in the analyzer host', () {
    test('reports a secret given to print, debugPrint, one that a variable '
        'holds, and a call that logging_calls names', () async {
      const source = r'''
import 'package:flutter/foundation.dart' as foundation;

void Function(String? message) debugPrint = print;

void trace(String message) {}

void report(String password, String accessToken, String apiKey) {
  print(password);
  foundation.debugPrint('token: $accessToken');
  debugPrint('key ' + apiKey);
  trace(password);
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'password', inside: 'print(password)'),
          rangeOfText(source, r"'token: $accessToken'"),
          rangeOfText(source, "'key ' + apiKey"),
          rangeOfText(source, 'password', inside: 'trace(password)'),
        ]),
        parameters: const SetRuleParameters(
          values: {
            'logging_calls': ['trace'],
          },
        ),
        against: withPackages,
      );
    });

    test('is silent for the length of a secret, a secret handed to project '
        'code, the token of a push message, also one the message names so, '
        'and debug-only code', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(r'''
import 'package:flutter/foundation.dart';

String mask(String secret) => secret;

void report(String token, String fcmToken) {
  print('token: ${token.length}');
  print(mask(token));
  print('push: $fcmToken');
  print('FCM Token: $token');
  debugPrint('FCM Token: ' + token);
  if (kDebugMode) debugPrint(token);
}
''', []),
        against: withPackages,
      );
    });
  });
}
