import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = SecretInLog();

  /// The project of every test uses the stand-in packages and Flutter, for
  /// `debugPrint` and the constants of the build modes.
  const withPackages = Placed(usesFlutter: true);

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of a text not reported before it, or a text and the
  /// text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<Object> texts, {
    Placed placed = withPackages,
    Map<String, Object?> parameters = const {},
  }) async {
    final seen = <String, int>{};
    ViolationRange placeOf(Object text) => switch (text) {
      (final String text, final String inside) => rangeOfText(
        source,
        text,
        inside: inside,
      ),
      final String text => rangeOfText(
        source,
        text,
        occurrence: seen.update(text, (n) => n + 1, ifAbsent: () => 0),
      ),
      _ => throw ArgumentError.value(text, 'text'),
    };
    expect(
      await violationsOf(rule, source, placed: placed, parameters: parameters),
      [for (final text in texts) isViolationOf(rule.name, placeOf(text))],
    );
  }

  group('secret_in_log declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix, with the rule parameter logging_calls, '
        'and of the security class of a secret written to a log', () {
      expect(rule.name, 'secret_in_log');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, [SecretInLog.loggingCalls]);
      expect(SecretInLog.loggingCalls.name, 'logging_calls');
      expect(SecretInLog.loggingCalls.defaultValue, isEmpty);
      expect(rule.security, const SecurityClass([532], MobileRisk.m9, 4.3));
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('secret_in_log reports', () {
    test('a secret given to print as it is, at the argument, with a message '
        'that names its kind', () async {
      const source = '''
void signIn(String password) {
  print(password);
}
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'password', occurrence: 1),
        ),
      ]);
      expect(
        violations.single.message,
        'This writes a password to the log, where other apps, crash reports '
        'and support tools can read it.',
      );
    });

    test('a secret interpolated or joined, read by a field, a property or a '
        'final local, given to debugPrint, log and a logger', () async {
      await expectReported(
        r'''
import 'package:flutter/foundation.dart';

class Session {
  Session(this.accessToken);

  final String accessToken;

  String? refreshToken;
}

class AppLogger {
  void info(String message) {}
}

void log(String message, {Object? error}) {}

void report(Session session, AppLogger logger, String? apiKey) {
  debugPrint('Signed in with ${session.accessToken}');
  log('refresh: ' + (session.refreshToken ?? 'none'));
  final key = apiKey!;
  logger.info('key $key');
  log('failed', error: session.accessToken);
}
''',
        [
          r"'Signed in with ${session.accessToken}'",
          "'refresh: ' + (session.refreshToken ?? 'none')",
          r"'key $key'",
          ('session.accessToken', 'error: session.accessToken'),
        ],
      );
    });

    test('a debugPrint that a variable holds, as Flutter declares it, and a '
        'call that logging_calls names', () async {
      await expectReported(
        r'''
void Function(String? message) debugPrint = print;

void trace(String message) {}

void report(String token, String secret) {
  debugPrint('token $token');
  trace(secret);
}
''',
        [r"'token $token'", ('secret', 'trace(secret)')],
        parameters: const {
          'logging_calls': ['trace'],
        },
      );
    });
  });

  group('secret_in_log is silent', () {
    test('for what tells nothing of the secret: its length, whether it is '
        'empty or null, and its hash code', () async {
      await expectReported(r'''
void report(String? token, String password) {
  print('token: ${token?.length}');
  print(password.isEmpty);
  print('signed in: ${token != null}');
  print(password.hashCode);
}
''', []);
    });

    test('for a secret handed to project code first, and for a value of '
        'another type or a constant of a key', () async {
      await expectReported(r'''
class CancelToken {}

class Keys {
  static const accessToken = 'access_token';
}

String mask(String secret) => '${secret.substring(0, 2)}…';

void report(String token, CancelToken cancelToken, int tokenCount) {
  print(mask(token));
  print('cancel: $cancelToken');
  print(tokenCount);
  print('stored under ${Keys.accessToken}');
}
''', []);
    });

    test('for an argument of a call that writes to no log, and for the token '
        'of a push message', () async {
      await expectReported(r'''
void send(String body) {}

void report(String password, String fcmToken) {
  send(password);
  print('push: $fcmToken');
  throw ArgumentError('bad password $password');
}
''', []);
    });

    test('for a token that the text written right before it in the message '
        'names as the token of a push message, and reports one that it '
        'names otherwise or does not name', () async {
      await expectReported(
        r'''
void report(String token, String apnsToken, String accessToken) {
  print('FCM Token: $token');
  print('Example: Got APNs token: ${token}');
  print('Push token of the device: $token');
  print('Signed token: $token');
  print('token: $accessToken, fcm token: $token');
  print('FCM ' + token);
}
''',
        [
          r"'Push token of the device: $token'",
          r"'Signed token: $token'",
          r"'token: $accessToken, fcm token: $token'",
          "'FCM ' + token",
        ],
      );
    });

    test('for a token that the text right before it names so, joined by + '
        'or among adjacent strings as well as interpolated, and reports one '
        'that it names otherwise', () async {
      await expectReported(
        r'''
void report(String token, String accessToken) {
  print('FCM Token: ' + token);
  print('FCM ' 'Token: ' + token + '.');
  print('Got APNs token: ' '$token');
  print('Signed token: ' + token);
  print('token: ' + accessToken + ', fcm token: ' + token);
}
''',
        [
          "'Signed token: ' + token",
          "'token: ' + accessToken + ', fcm token: ' + token",
        ],
      );
    });

    test('in debug-only code', () async {
      await expectReported(r'''
import 'package:flutter/foundation.dart';

void report(String token) {
  if (kDebugMode) debugPrint('token $token');
  assert(() {
    print(token);
    return true;
  }());
}
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        '''
void report(String token) => print(token);
''',
        [],
        placed: const Placed(path: 'test/report_test.dart', usesFlutter: true),
      );
    });
  });
}
