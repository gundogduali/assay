import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// [part] repeated to [length] characters.
String _filled(String part, int length) =>
    (part * (length ~/ part.length + 1)).substring(0, length);

/// Credentials of the shapes of providers and keys that are public by
/// design, made at run time from their parts, so that no source of the
/// repository holds one.
final String _githubToken = ['gh', 'p_', _filled('aB3dE', 36)].join();
final String _stripeSecret = ['sk', '_live_', _filled('aZ9', 24)].join();
final String _googleKey = ['AI', 'za', _filled('Sy9_-x', 35)].join();
final String _revenueCatKey = ['ap', 'pl_', _filled('aZ9', 24)].join();
final String _stripePublishable = ['pk', '_live_', _filled('aZ9', 24)].join();
final String _postHogToken = ['ph', 'c_', _filled('aZ9', 43)].join();
final String _certificatePin = [
  'sha',
  '256/',
  _filled('k3Xn+/Y', 43),
  '=',
].join();
final String _anonymousKey = [
  for (final part in [
    {'alg': 'HS256'},
    {'role': 'anon'},
  ])
    base64Url.encode(utf8.encode(jsonEncode(part))).replaceAll('=', ''),
  _filled('Sg9x', 43),
].join('.');

void main() {
  const rule = HardCodedCredential();

  /// The project of every test uses the stand-in packages: encrypt, crypto
  /// and Flutter's build modes.
  const withPackages = Placed(usesFlutter: true);

  /// Asserts that the rule reports [source] exactly at [texts], each a
  /// text, or a text and the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<Object> texts, {
    Placed placed = withPackages,
  }) async {
    ViolationRange placeOf(Object text) => switch (text) {
      (final String text, final String inside) => rangeOfText(
        source,
        text,
        inside: inside,
      ),
      final String text => rangeOfText(source, text),
      _ => throw ArgumentError.value(text, 'text'),
    };
    expect(await violationsOf(rule, source, placed: placed), [
      for (final text in texts) isViolationOf(rule.name, placeOf(text)),
    ]);
  }

  group('hard_coded_credential declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its own, '
        'of the security class of credentials and keys written into the '
        'source', () {
      expect(rule.name, 'hard_coded_credential');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.security,
        const SecurityClass([798, 321], MobileRisk.m1, 7.8),
      );
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('hard_coded_credential reports', () {
    test('a text of a credential shape wherever it is, with a message that '
        'names its kind and never its value', () async {
      final source =
          '''
void publish(void Function(String) send) {
  send('$_githubToken');
}

const deployment = '$_stripeSecret';
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, "'$_githubToken'")),
        isViolationOf(rule.name, rangeOfText(source, "'$_stripeSecret'")),
      ]);
      expect(
        violations.first.message,
        'This is a GitHub token written into the source: whoever has the app '
        'has it.',
      );
      expect(violations.last.message, contains('a Stripe secret key'));
      for (final violation in violations) {
        expect(violation.message, isNot(contains(_filled('aZ9', 24))));
        expect(violation.howToFix, rule.howToFix);
      }
    });

    test('a secret-like value bound to a credential name, with a message '
        'that names the kind and the name', () async {
      const source = '''
const adminPassword = 'hunter22';
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, "'hunter22'")),
      ]);
      expect(
        violations.single.message,
        "This is a password bound to 'adminPassword', written into the "
        'source: whoever has the app has it.',
      );
    });

    test('a value bound as a field, a default value, the right side of an '
        'assignment, a named argument, a map entry and an index under a key, '
        'and adjacent strings joined', () async {
      await expectReported(
        '''
class Account {
  Account({this.clientSecret = 'Zt9vQx2LmR'});

  final String clientSecret;

  static const apiKey = 'k3yV4lu3Xy';

  String? token;
}

void login({required String password}) {}

void configure(Account account, Map<String, String> headers) {
  account.token = 'tok3nV4lu3';
  login(password: 'P4ssw0rd!');
  final body = {'client_secret': 'S3cr3tV4lu3'};
  headers['x-api-key'] = 'Ap1K3yV4lu3';
  const pin = 'hunter' '2222';
  print([body, pin]);
}
''',
        [
          "'Zt9vQx2LmR'",
          "'k3yV4lu3Xy'",
          "'tok3nV4lu3'",
          "'P4ssw0rd!'",
          "'S3cr3tV4lu3'",
          "'Ap1K3yV4lu3'",
          "'hunter' '2222'",
        ],
      );
    });

    test('the value of an Authorization header of a bearer token or of a '
        'basic authorization, in any case', () async {
      await expectReported(
        '''
const headers = {
  'Authorization': 'Bearer Zt9vQx2LmRk3y',
  'proxy-authorization': 'Basic dXNlcjpwYXNzd29yZA==',
};
''',
        ["'Bearer Zt9vQx2LmRk3y'", "'Basic dXNlcjpwYXNzd29yZA=='"],
      );
    });

    test('the material of a key: the text of a key of package:encrypt, a key '
        'of zeros, and the literal key of an Hmac of package:crypto', () async {
      const source = '''
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';

final keys = [
  Key.fromUtf8('my 32 length key................'),
  Key.fromBase64('c2VjcmV0'),
  Key.allZerosOfLength(32),
];

final signers = [
  Hmac(sha256, utf8.encode('signing')),
  Hmac(sha256, [1, 2, 3]),
  Hmac(sha256, 'signing'.codeUnits),
];
''';
      await expectReported(source, [
        "'my 32 length key................'",
        "'c2VjcmV0'",
        'Key.allZerosOfLength(32)',
        "utf8.encode('signing')",
        '[1, 2, 3]',
        "'signing'.codeUnits",
      ]);
      final violations = await violationsOf(rule, source, placed: withPackages);
      expect(violations.map((violation) => violation.message).toSet(), {
        'This is an encryption key written into the source: whoever has the '
            'app has it.',
        'This is an encryption key of zeros written into the source: whoever '
            'has the app has it.',
        'This is the key of an HMAC written into the source: whoever has the '
            'app has it.',
      });
    });

    test('a key under a name of an API key that tells no search-only key, '
        'as the apiKey of a client of search: the key of an administrator '
        'has the same shape', () async {
      await expectReported(
        '''
class SearchClient {
  SearchClient({required this.appId, required this.apiKey});

  final String appId;
  final String apiKey;
}

final client = SearchClient(
  appId: 'latency',
  apiKey: '927c3fe76d4b52c5a2912973f35a3077',
);
''',
        ["'927c3fe76d4b52c5a2912973f35a3077'"],
      );
    });

    test('a credential in a profile build, which runs on devices', () async {
      await expectReported(
        '''
import 'package:flutter/foundation.dart';

String? password() => kProfileMode ? null : 'hunter22';

void login({String? password}) {
  if (kProfileMode) login(password: 'hunter22');
}
''',
        [("'hunter22'", "login(password: 'hunter22')")],
      );
    });
  });

  group('hard_coded_credential is silent', () {
    test('for a key that is public by design', () async {
      await expectReported('''
class FirebaseOptions {
  const FirebaseOptions({required this.apiKey, required this.appId});

  final String apiKey;
  final String appId;
}

const android = FirebaseOptions(
  apiKey: '$_googleKey',
  appId: '1:1234567890:android:a1b2c3d4e5',
);
const revenueCatApiKey = '$_revenueCatKey';
const stripeApiKey = '$_stripePublishable';
const supabaseApiKey = '$_anonymousKey';
''', []);
    });

    test('for a value that fails the test of a secret, a regular expression '
        'among them, and for a name that names no credential', () async {
      await expectReported(r'''
class Routes {
  static const forgotPassword = '/forgot-password';
}

const tokenKey = 'auth_token';
const kAuthToken = 'auth_token_v2';
const passwordHint = 'Min8chars1';
const shareLinkTokenQueryParameter = 'tk1234567';
const fcmToken = 'f1234567890abc';
const cancelToken = 'c1234567890abc';
const tokenPattern = r'[A-Za-z0-9_]{36}';
const _jsonWebToken = r'eyJ[A-Za-z0-9_-]+[.]eyJ[A-Za-z0-9_-]+';

void login({String password = '', String? token, String? apiKey}) {}

void run(String suffix) {
  login(password: 'password');
  login(token: '');
  login(apiKey: 'YOUR_API_KEY');
  login(password: 'changeme12');
  login(password: 'hunter$suffix');
  login(password: const String.fromEnvironment('PASSWORD'));
}
''', []);
    });

    test('for the pin of a certificate, under the name of a pin of a '
        'certificate or under any name', () async {
      await expectReported('''
const certificatePin = '$_certificatePin';

Map<String, String> pinning() => {'sslPin': '$_certificatePin'};

const pins = {'pin': '$_certificatePin'};
''', []);
    });

    test('for the keys of the clients of analytics and search that their '
        'providers document as public, under their usual names: the project '
        'token of PostHog and of Mixpanel and a search-only key', () async {
      await expectReported('''
const postHogApiKey = '$_postHogToken';
const mixpanelToken = '0a1b2c3d4e5f60718293a4b5c6d7e8f9';
const algoliaSearchApiKey = '927c3fe76d4b52c5a2912973f35a3077';
''', []);
    });

    test('for the name of a key of the preferences in camelCase, and for a '
        'label of a translation written as one word', () async {
      await expectReported('''
abstract final class StorageKeys {
  static const authToken = 'authorizationToken';
  static const accessToken = 'userAccessTokenKey';
  static const refreshToken = 'savedRefreshToken';
  static const sessionToken = 'CurrentSessionToken';
}

const germanTexts = {
  'password': 'Passwort',
  'confirmPassword': 'Passwortbestätigung',
  'forgotPassword': 'Passwortvergessen?',
};
''', []);
    });

    test('for a key that is not written into the source, a random one of '
        'fromLength among them', () async {
      await expectReported('''
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';

Key random() => Key.fromSecureRandom(32);

Key newKey() => Key.fromLength(32);

Hmac signer(List<int> key) => Hmac(sha256, key);
''', []);
    });

    test('in debug-only code', () async {
      await expectReported('''
import 'package:flutter/foundation.dart';

void login({String? password}) {}

void prefill(void Function(String) send) {
  if (kDebugMode) {
    login(password: 'hunter22');
    send('$_githubToken');
  }
  assert(() {
    login(password: 'hunter22');
    return true;
  }());
}
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        '''
const adminPassword = 'hunter22';
const deployment = '$_stripeSecret';
''',
        [],
        placed: const Placed(path: 'test/login_test.dart', usesFlutter: true),
      );
    });
  });
}
