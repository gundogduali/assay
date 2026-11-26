import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:test/test.dart';

/// [part] repeated to [length] characters.
String _filled(String part, int length) =>
    (part * (length ~/ part.length + 1)).substring(0, length);

/// A JSON web token whose payload is [payload]; its parts are made here, so
/// that no source holds a token.
String _token(Map<String, Object?> payload) {
  String part(Object? json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return [
    part({'alg': 'HS256', 'typ': 'JWT'}),
    part(payload),
    _filled('Sg9x', 43),
  ].join('.');
}

/// A key of the PEM format, of [kind] and with [body], made here from its
/// parts.
String _pem(String kind, String body) => [
  '-' * 5,
  'BEGIN ${kind}PRIVATE KEY',
  '-' * 5,
  '\n$body\n',
  '-' * 5,
  'END ${kind}PRIVATE KEY',
  '-' * 5,
].join();

/// A credential of each shape, made at run time from its parts, with the
/// words that the rules give its kind.
final Map<String, String> _ofEachShape = {
  'a private key': _pem('RSA ', _filled('MIIEow+/Ab3', 64)),
  'a GitHub token': ['gh', 'p_', _filled('aB3dE', 36)].join(),
  'a GitLab token': ['gl', 'pat-', _filled('xY7_z', 20)].join(),
  'a Slack token': ['xo', 'xb-', _filled('1234-ab', 30)].join(),
  'a Slack webhook URL': [
    'https://hooks.slack.com/services/',
    'T${_filled('A1B2', 8)}/B${_filled('C3D4', 8)}/',
    _filled('aZ9', 24),
  ].join(),
  'a Discord webhook URL': [
    'https://discord.com/api/webhooks/',
    _filled('1234', 18),
    '/',
    _filled('aZ_9-', 68),
  ].join(),
  'a Stripe secret key': ['sk', '_live_', _filled('aZ9', 24)].join(),
  'a Google OAuth client secret': ['GOC', 'SPX-', _filled('aZ_9', 28)].join(),
  'a Firebase Cloud Messaging server key': [
    'AAAA',
    _filled('aZ9', 7),
    ':',
    _filled('APA91b_Z-', 140),
  ].join(),
  'an OpenAI API key': ['sk', '-proj-', _filled('aZ9_-', 40)].join(),
  'an Anthropic API key': ['sk', '-ant-', _filled('api03-aZ9', 40)].join(),
  'a SendGrid API key': [
    'SG.',
    _filled('aZ9_', 22),
    '.',
    _filled('bY8-', 43),
  ].join(),
  'an npm token': ['np', 'm_', _filled('aZ9', 36)].join(),
  'a PyPI token': ['py', 'pi-AgEIcHlwaS5vcmc', _filled('aZ9_', 60)].join(),
  'a Shopify token': ['sh', 'pat_', _filled('a1b2c3', 32)].join(),
  'a Square secret': ['sq', '0csp-', _filled('aZ9_-', 43)].join(),
  'a Telegram bot token': ['123456789', ':AA', _filled('aZ9_-', 33)].join(),
  'a Hugging Face token': ['h', 'f_', _filled('aZ9', 34)].join(),
  'a Supabase service-role key': _token({
    'iss': 'supabase',
    'role': 'service_role',
  }),
};

void main() {
  group('the credential shapes', () {
    test('find a credential of each shape, with its kind, in a text that is '
        'it or that holds it', () {
      for (final MapEntry(key: kind, value: credential)
          in _ofEachShape.entries) {
        expect(credentialShapeIn(credential)?.kind, kind, reason: kind);
        expect(
          credentialShapeIn('Bearer $credential'),
          isNotNull,
          reason: kind,
        );
      }
    });

    test('are a table of one shape of each kind', () {
      expect([
        for (final shape in credentialShapes) shape.kind,
      ], _ofEachShape.keys);
    });

    test('find no credential that runs on into more of its letters, nor a '
        'token one character short', () {
      final github = _ofEachShape['a GitHub token'] ?? '';

      expect(credentialShapeIn('x$github'), isNull);
      expect(credentialShapeIn('${github}x'), isNull);
      expect(credentialShapeIn(github.substring(0, github.length - 1)), isNull);
    });

    test('find a private key only with its body and its last line', () {
      final key = _ofEachShape['a private key'] ?? '';

      expect(credentialShapeIn(_pem('', _filled('MIIEvQ+/', 40))), isNotNull);
      expect(credentialShapeIn(key.substring(0, key.indexOf('\n'))), isNull);
      expect(credentialShapeIn(_pem('RSA ', '')), isNull);
    });

    test('find a JSON web token only where it bears the service role', () {
      expect(credentialShapeIn(_token({'role': 'anon'})), isNull);
      expect(credentialShapeIn(_token({'sub': '42'})), isNull);
    });

    test('find no test key of Stripe and no identifier of an access key', () {
      expect(
        credentialShapeIn(['sk', '_test_', _filled('a9', 24)].join()),
        isNull,
      );
      expect(credentialShapeIn(['AK', 'IA', _filled('A9', 16)].join()), isNull);
    });

    test('hold no shape in their own source', () {
      final source = File(
        'lib/src/rules/credential_shapes.dart',
      ).readAsStringSync();

      expect(credentialShapeIn(source), isNull);
    });
  });

  group('a key that is public by design', () {
    test('is an API key of Google, a publishable key of Stripe, a public key '
        "of RevenueCat's SDK, a public token of Mapbox and a JSON web token "
        'that bears no service role', () {
      for (final key in [
        ['AI', 'za', _filled('Sy9_-x', 35)].join(),
        ['pk', '_live_', _filled('aZ9', 24)].join(),
        ['pk', '_test_', _filled('aZ9', 24)].join(),
        ['ap', 'pl_', _filled('aZ9', 24)].join(),
        ['go', 'og_', _filled('aZ9', 24)].join(),
        ['am', 'zn_', _filled('aZ9', 24)].join(),
        ['st', 'rp_', _filled('aZ9', 24)].join(),
        ['pk', '.eyJ', _filled('aZ9', 30), '.', _filled('bY8', 20)].join(),
        _token({'role': 'anon'}),
      ]) {
        expect(isPublicKey(key), isTrue, reason: key);
        expect(looksLikeSecretValue(key, name: 'apiKey'), isFalse, reason: key);
      }
    });

    test('is an API key of Google that runs on past its 39 characters, as '
        'the one of an example app of a package does: no secret begins '
        'with its prefix', () {
      final key = ['AI', 'za', _filled('Sy9_-x', 35), '-G72PVU'].join();

      expect(isPublicKey(key), isTrue);
      expect(looksLikeSecretValue(key, name: 'apiKey'), isFalse);
    });

    test('is a project token of PostHog and the pin of a certificate, the '
        'digest of its public key in base64', () {
      for (final key in [
        ['ph', 'c_', _filled('aZ9', 43)].join(),
        ['sha', '256/', _filled('k3Xn+/Y', 43), '='].join(),
      ]) {
        expect(isPublicKey(key), isTrue, reason: key);
        expect(looksLikeSecretValue(key, name: 'apiKey'), isFalse, reason: key);
      }
    });

    test('is no secret key and no service-role key', () {
      expect(isPublicKey(['ph', 'x_', _filled('aZ9', 43)].join()), isFalse);
      expect(isPublicKey(['sha', '256/', _filled('k3Xn', 20)].join()), isFalse);
      expect(isPublicKey(_ofEachShape['a Stripe secret key'] ?? ''), isFalse);
      expect(
        isPublicKey(_ofEachShape['a Supabase service-role key'] ?? ''),
        isFalse,
      );
      expect(isPublicKey('hunter22'), isFalse);
    });
  });

  group('a secret-like value', () {
    test('has a digit, or 16 characters or more with both cases or the '
        'punctuation of base64, within 8 to 1000 characters', () {
      for (final value in [
        'hunter22',
        'Zt9vQx2LmR',
        'XKqzWPLmRtVbNcJd',
        'dGhpcyBpcyBzZWNyZXQ=',
        '5f4dcc3b5aa765d61d8327deb882cf99',
        '123e4567-e89b-12d3-a456-426614174000',
        _filled('aZ9', 1000),
      ]) {
        expect(
          looksLikeSecretValue(value, name: 'password'),
          isTrue,
          reason: value,
        );
      }
    });

    test('is not too short, too long, of white space or without variety', () {
      for (final value in [
        '',
        'abc1234',
        _filled('aZ9', 1001),
        'hunter 22',
        'password',
        'abcdefghijklmnopqr',
        'ABCDEFGHIJKLMNOPQR',
      ]) {
        expect(
          looksLikeSecretValue(value, name: 'password'),
          isFalse,
          reason: value,
        );
      }
    });

    test('is no template, regular expression, URL, path, e-mail address, '
        'file name, dotted identifier or name of a key', () {
      for (final value in const [
        r'$password1',
        '{{password1}}',
        'Hello%s12345',
        r'eyJ[A-Za-z0-9_-]+\.eyJ[0-9]',
        r'^\d{4}-\d{2}$',
        '[A-Z0-9]{36}',
        'https://shop.dev/a1',
        'www.shop1.dev',
        '/forgot-password',
        './secrets1',
        'assets/images/a1.png',
        'admin1@shop.dev',
        'logo2.png',
        'com.example1.app',
        'auth_token',
        'refresh-token-2',
        'v2_auth_token',
        'AUTH_TOKEN_2',
      ]) {
        expect(
          looksLikeSecretValue(value, name: 'password'),
          isFalse,
          reason: value,
        );
      }
    });

    test('is no name of a key in camelCase or PascalCase, whose capitals '
        'each begin a word, and no label in a natural language, with or '
        'without a final mark', () {
      for (final value in const [
        'authorizationToken',
        'userAccessTokenKey',
        'savedRefreshToken',
        'CurrentSessionToken',
        'Passwortbestätigung',
        'Passwortvergessen?',
        'NeuesPasswortBestätigen!',
        'Passwort-Bestätigung:',
        'MotDePasseOublié.',
      ]) {
        expect(
          looksLikeSecretValue(value, name: 'password'),
          isFalse,
          reason: value,
        );
      }
      for (final value in const [
        'XKqzWPLmRtVbNcJd',
        'aBcDeFgHiJkLmNoP',
        'Passw0rtbestätigung',
      ]) {
        expect(
          looksLikeSecretValue(value, name: 'password'),
          isTrue,
          reason: value,
        );
      }
    });

    test('is not its name or a word of it, and holds no placeholder', () {
      for (final value in const [
        'YourPassword1',
        'xxx-12345',
        'example123',
        'sample-99a',
        'dummy1234',
        'placeholder1',
        'changeme12',
        'TODO-1234',
        'fixme1234',
        'insert-1234',
        'Replace1234',
        'redacted123',
        'abc***123',
        '11111111',
        '********',
      ]) {
        expect(
          looksLikeSecretValue(value, name: 'password'),
          isFalse,
          reason: value,
        );
      }
      expect(looksLikeSecretValue('Token2Key', name: 'Token2Key'), isFalse);
      expect(looksLikeSecretValue('token2key', name: 'Token2Key'), isFalse);
    });
  });
}
