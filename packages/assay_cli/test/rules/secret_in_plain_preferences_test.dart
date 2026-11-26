import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = SecretInPlainPreferences();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of a text not reported before it.
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Placed placed = const Placed(),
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

  group('secret_in_plain_preferences declares', () {
    test('that it is an advisory rule of Flutter whose lowest preset is '
        'recommended, without a fix and a rule parameter of its own, of the '
        'security class of a secret kept in plain text', () {
      expect(rule.name, 'secret_in_plain_preferences');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.security,
        const SecurityClass([312, 922], MobileRisk.m9, 5.5),
      );
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('secret_in_plain_preferences reports', () {
    test('a text kept under the key of a credential, from the name of the '
        'method on, with a message that names what it keeps', () async {
      const source = '''
import 'package:shared_preferences/shared_preferences.dart';

Future<void> save(SharedPreferences preferences, String value) async {
  await preferences.setString('refresh_token', value);
  await preferences.setString('credentials', value);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, "setString('refresh_token', value)"),
        ),
        isViolationOf(
          rule.name,
          rangeOfText(source, "setString('credentials', value)"),
        ),
      ]);
      expect(violations.map((violation) => violation.message), [
        "SharedPreferences keeps this token in plain text in the app's files.",
        'SharedPreferences keeps these credentials in plain text in the '
            "app's files.",
      ]);
    });

    test('a key held by a constant, a value read by a credential name, and '
        'an element of a list of texts, of each of the three kinds of '
        'preferences', () async {
      await expectReported(
        '''
import 'package:shared_preferences/shared_preferences.dart';

const kRefreshTokenKey = 'refresh_token';

class Keys {
  static const password = 'user.password';
}

class Session {
  Session(this.accessToken);

  final String accessToken;
}

Future<void> save(
  SharedPreferences preferences,
  SharedPreferencesAsync asynchronous,
  SharedPreferencesWithCache cached,
  Session session,
  String pin,
) async {
  await asynchronous.setString(kRefreshTokenKey, 'a');
  await asynchronous.setString('session', session.accessToken);
  await cached.setStringList('recent', ['a', pin]);
  await preferences.setString(Keys.password, 'b');
}
''',
        [
          "setString(kRefreshTokenKey, 'a')",
          "setString('session', session.accessToken)",
          "setStringList('recent', ['a', pin])",
          "setString(Keys.password, 'b')",
        ],
      );
    });
  });

  group('secret_in_plain_preferences is silent', () {
    test('for the token of push messages and of a page of results', () async {
      await expectReported('''
import 'package:shared_preferences/shared_preferences.dart';

Future<void> save(
  SharedPreferences preferences,
  String fcmToken,
  String deviceToken,
) async {
  await preferences.setString('fcm_token', fcmToken);
  await preferences.setString('device', deviceToken);
  await preferences.setString('nextPageToken', 'abc');
}
''', []);
    });

    test('for a value kept under a key that names a token of push messages '
        'or of a page of results, whatever the name of the value', () async {
      await expectReported('''
import 'package:shared_preferences/shared_preferences.dart';

const kPushTokenKey = 'push_token_key';

Future<void> keep(
  SharedPreferences preferences,
  String? token,
  String pageToken,
) async {
  await preferences.setString('fcm_token', token!);
  await preferences.setString('deviceToken', token);
  await preferences.setString(kPushTokenKey, token);
  await preferences.setString('next_page_token', token);
}
''', []);
    });

    test('for a flag, a number and a text that is no secret, and for a '
        'secret handed to project code first', () async {
      await expectReported('''
import 'package:shared_preferences/shared_preferences.dart';

String sealed(String text) => text;

Future<void> save(
  SharedPreferences preferences,
  String token,
  String locale,
) async {
  await preferences.setBool('rememberPassword', true);
  await preferences.setInt('pin', 3);
  await preferences.setString('locale', locale);
  await preferences.setString('session', sealed(token));
}
''', []);
    });

    test('in debug-only code', () async {
      await expectReported('''
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> save(SharedPreferences preferences, String token) async {
  if (kDebugMode) await preferences.setString('token', token);
}
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        '''
import 'package:shared_preferences/shared_preferences.dart';

Future<void> save(SharedPreferences preferences, String token) =>
    preferences.setString('token', token);
''',
        [],
        placed: const Placed(path: 'test/preferences_test.dart'),
      );
    });
  });
}
