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
