import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `secret_in_plain_preferences`: a part of the
/// places of its own-harness tests in the `assay_cli` package. The project
/// uses the stand-in packages, shared_preferences among them.
void main() {
  const rule = SecretInPlainPreferences();

  group('secret_in_plain_preferences in the analyzer host', () {
    test('reports a text kept under the key of a credential, literal or '
        'constant, and one read by a credential name', () async {
      const source = '''
import 'package:shared_preferences/shared_preferences.dart';

const kRefreshTokenKey = 'refresh_token';

Future<void> save(
  SharedPreferences preferences,
  SharedPreferencesAsync asynchronous,
  String value,
  String password,
) async {
  await preferences.setString('auth_token', value);
  await asynchronous.setString(kRefreshTokenKey, value);
  await preferences.setString('user', password);
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, "setString('auth_token', value)"),
          rangeOfText(source, 'setString(kRefreshTokenKey, value)'),
          rangeOfText(source, "setString('user', password)"),
        ]),
      );
    });

    test('is silent for the token of push messages, whatever the name of '
        'the value kept under a key that names one, a flag and a text that '
        'is no secret', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:shared_preferences/shared_preferences.dart';

Future<void> save(
  SharedPreferences preferences,
  String fcmToken,
  String token,
) async {
  await preferences.setString('fcm_token', fcmToken);
  await preferences.setString('deviceToken', token);
  await preferences.setBool('rememberPassword', true);
  await preferences.setString('locale', 'en');
}
''', []),
      );
    });
  });
}
