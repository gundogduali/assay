import 'package:assay/assay.dart';
import 'package:test/test.dart';

void main() {
  group('the words of a name', () {
    test('are split where the case changes, before the last capital of a run '
        'that a lower-case letter follows, and at every character that is '
        'no letter, digits among them, all in lower case', () {
      expect(NameWords.of('adminPassword').words, ['admin', 'password']);
      expect(NameWords.of('APIKey').words, ['api', 'key']);
      expect(NameWords.of('HTTPClient').words, ['http', 'client']);
      expect(NameWords.of('client_secret').words, ['client', 'secret']);
      expect(NameWords.of('x-api-key').words, ['x', 'api', 'key']);
      expect(NameWords.of('auth.token').words, ['auth', 'token']);
      expect(NameWords.of('API_KEY').words, ['api', 'key']);
      expect(NameWords.of('secret2').words, ['secret']);
      expect(NameWords.of('oauth2Token').words, ['oauth', 'token']);
      expect(NameWords.of('kRefreshTokenKey').words, [
        'k',
        'refresh',
        'token',
        'key',
      ]);
      expect(NameWords.of('_').words, isEmpty);
    });

    test('give the last word and the last two', () {
      final words = NameWords.of('stripeSecretKey');

      expect(words.last, 'key');
      expect(words.lastTwo, 'secret key');
      expect(NameWords.of('token').lastTwo, '');
      expect(NameWords.of('').last, '');
    });
  });

  group('a credential name', () {
    test('ends with a word of a secret that proves who someone is, and says '
        'what it names', () {
      expect(
        {
          for (final name in const [
            'adminPassword',
            'db_passwd',
            'PWD',
            'walletPassphrase',
            'passcode',
            'userPin',
            'otp',
            'clientSecret',
            'refreshToken',
            'credential',
            'awsCredentials',
            'APIKEY',
          ])
            name: credentialKindOf(name),
        },
        {
          'adminPassword': 'a password',
          'db_passwd': 'a password',
          'PWD': 'a password',
          'walletPassphrase': 'a passphrase',
          'passcode': 'a passcode',
          'userPin': 'a PIN',
          'otp': 'a one-time password',
          'clientSecret': 'a secret',
          'refreshToken': 'a token',
          'credential': 'a credential',
          'awsCredentials': 'credentials',
          'APIKEY': 'an API key',
        },
      );
    });

    test('ends with the two words of a key or of a session', () {
      expect(
        {
          for (final name in const [
            'apiKey',
            'x-api-key',
            'privateKey',
            'STRIPE_SECRET_KEY',
            'awsAccessKey',
            'signingKey',
            'encryptionKey',
            'masterKey',
            'sessionId',
          ])
            name: credentialKindOf(name),
        },
        {
          'apiKey': 'an API key',
          'x-api-key': 'an API key',
          'privateKey': 'a private key',
          'STRIPE_SECRET_KEY': 'a secret key',
          'awsAccessKey': 'an access key',
          'signingKey': 'a signing key',
          'encryptionKey': 'an encryption key',
          'masterKey': 'a master key',
          'sessionId': 'a session ID',
        },
      );
    });

    test('is no name whose last word names no credential, nor a token of a '
        'push message, a page of results, a synchronisation or the '
        'cancellation of a request', () {
      for (final name in const [
        'passwordHint',
        'passwordController',
        'shareLinkTokenQueryParameter',
        'tokenCount',
        'tokenKey',
        'kRefreshTokenKey',
        'publicKey',
        'keyId',
        'forgotPasswordRoute',
        'fcmToken',
        'pushToken',
        'deviceToken',
        'apnsToken',
        'registrationToken',
        'messagingToken',
        'notificationToken',
        'nextPageToken',
        'pageToken',
        'continuationToken',
        'syncToken',
        'cancelToken',
        'label',
      ]) {
        expect(isCredentialName(name), isFalse, reason: name);
        expect(credentialKindOf(name), isNull, reason: name);
      }
    });

    test('is no PIN of a certificate or of a public key, which pins the '
        'server a connection may reach and is public', () {
      for (final name in const [
        'certificatePin',
        'certPin',
        'sslPin',
        'tlsPin',
        'spkiPin',
        'publicKeyPin',
        'public_key_pin',
        'kServerCertificatePin',
      ]) {
        expect(credentialKindOf(name), isNull, reason: name);
      }
      for (final name in const ['pin', 'userPin', 'cardPin', 'keyPin']) {
        expect(credentialKindOf(name), 'a PIN', reason: name);
      }
    });

    test('is no project token of Mixpanel and no search-only API key, which '
        'their providers document as public, and is any other token and API '
        'key of either', () {
      for (final name in const [
        'mixpanelToken',
        'kMixpanelProjectToken',
        'MIXPANEL_TOKEN',
        'searchApiKey',
        'algoliaSearchApiKey',
        'searchOnlyApiKey',
        'ALGOLIA_SEARCH_ONLY_API_KEY',
      ]) {
        expect(credentialKindOf(name), isNull, reason: name);
      }
      for (final name in const [
        'mixpanelSecret',
        'mixpanelApiSecret',
        'algoliaApiKey',
        'algoliaAdminApiKey',
        'searchToken',
      ]) {
        expect(isCredentialName(name), isTrue, reason: name);
      }
    });

    test('names a token that is no secret where a word of it is such a '
        'token, whatever words follow it', () {
      for (final name in const [
        'fcm_token',
        'deviceToken',
        'push_token_key',
        'next_page_token',
        'kApnsTokenSaved',
      ]) {
        expect(namesTokenOfNoSecret(name), isTrue, reason: name);
      }
      for (final name in const ['token', 'auth_token', 'tokenKey', 'device']) {
        expect(namesTokenOfNoSecret(name), isFalse, reason: name);
      }
    });

    test('is a token after any other word, a token of a session or of an '
        'access among them', () {
      for (final name in const ['accessToken', 'idToken', 'bearerToken']) {
        expect(isCredentialName(name), isTrue, reason: name);
      }
    });
  });

  group('a text that may hold a credential name', () {
    test('is every text that holds one, written in any of the ways its words '
        'are, between the quotes of a key or after the indent of one', () {
      final names = [
        for (final words in _credentialWords)
          for (final before in const ['', 'admin', 'Admin', 'ADMIN', 'x2'])
            for (final separator in const ['', '_', '-', '.'])
              for (final written in _writtenWays(words))
                '$before$separator${written.join(separator)}',
      ];

      for (final name in names) {
        if (!isCredentialName(name)) continue;
        for (final text in ['{"$name": 1}', '  $name: x\n', '$name=1']) {
          expect(mayHoldCredentialName(text), isTrue, reason: text);
        }
      }
      expect(names.where(isCredentialName), hasLength(greaterThan(1000)));
    });

    test('is no text whose words hold none of the words a credential name '
        'ends with, though their letters do', () {
      for (final text in const [
        '{"nm": "Spinner", "ty": 4, "ks": {"k": [0, 100]}}',
        'shopping: "Mapping the compass"\n',
        '{"keyboard": "passenger", "PINCODE": 1, "PINS": 2, "pINs": 3}',
        '{"secretary": "tokens", "Otps": 0, "xpin": "Xpwd"}',
      ]) {
        expect(mayHoldCredentialName(text), isFalse, reason: text);
      }
    });
  });

  group('a name of a secret value', () {
    test('is a credential name, or names a nonce, a salt, an IV, a verifier, '
        'a session or a code of an invitation, a reset or a verification', () {
      for (final name in const [
        'password',
        'nonce',
        'passwordSalt',
        'iv',
        'codeVerifier',
        'sessionId',
        'inviteCode',
        'resetCode',
        'verificationCode',
      ]) {
        expect(isSecretValueName(name), isTrue, reason: name);
      }
    });

    test('is no other name', () {
      for (final name in const [
        'code',
        'countryCode',
        'ivory',
        'salary',
        'fcmToken',
        'passwordLength',
      ]) {
        expect(isSecretValueName(name), isFalse, reason: name);
      }
    });

    test('names its kind in words for a message, that of a credential for a '
        'credential name', () {
      expect(
        {
          for (final name in const [
            'adminPassword',
            'createNonce',
            'passwordSalt',
            'iv',
            'codeVerifier',
            'sessionId',
            'inviteCode',
            'resetCode',
            'verificationCode',
            'countryCode',
          ])
            name: secretValueKindOf(name),
        },
        {
          'adminPassword': 'a password',
          'createNonce': 'a nonce',
          'passwordSalt': 'a salt',
          'iv': 'an initialization vector',
          'codeVerifier': 'a verifier',
          'sessionId': 'a session ID',
          'inviteCode': 'an invite code',
          'resetCode': 'a reset code',
          'verificationCode': 'a verification code',
          'countryCode': null,
        },
      );
    });
  });
}

/// The words of the credential names: those a name ends with, and the two
/// words a name of a key or of a session ID ends with.
const _credentialWords = [
  ['password'],
  ['passwd'],
  ['pwd'],
  ['passphrase'],
  ['passcode'],
  ['pin'],
  ['otp'],
  ['secret'],
  ['token'],
  ['credential'],
  ['credentials'],
  ['apikey'],
  ['api', 'key'],
  ['private', 'key'],
  ['secret', 'key'],
  ['access', 'key'],
  ['signing', 'key'],
  ['encryption', 'key'],
  ['master', 'key'],
  ['session', 'id'],
];

/// Every way of writing [words], each in lower case, with a capital first
/// or in capitals.
Iterable<List<String>> _writtenWays(List<String> words) sync* {
  if (words.isEmpty) {
    yield const [];
    return;
  }
  final [first, ...rest] = words;
  for (final written in [
    first,
    '${first[0].toUpperCase()}${first.substring(1)}',
    first.toUpperCase(),
  ]) {
    for (final others in _writtenWays(rest)) {
      yield [written, ...others];
    }
  }
}
