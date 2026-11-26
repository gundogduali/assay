/// What the rules of security read from a name: its words, and whether it
/// names a credential or another value that has to stay secret.
library;

/// The words of a name, in lower case, in the order they are written.
final class NameWords {
  /// The words of [name]: it is split where its case changes from lower to
  /// upper (`adminPassword`), before the last capital of a run of them
  /// that a lower-case letter follows (`APIKey`), and at every character
  /// that is no letter, the digits among them (`api_key`, `x-api-key`,
  /// `auth.token`, `secret2`).
  NameWords.of(String name)
    : words = List.unmodifiable([
        for (final match in _word.allMatches(name))
          if (match[0] case final word?) word.toLowerCase(),
      ]);

  /// The words, in lower case, in the order they are written.
  final List<String> words;

  /// The last word, or the empty text for a name without a letter.
  String get last => _fromEnd(1);

  /// The last two words joined by a space, or the empty text for a name of
  /// fewer.
  String get lastTwo => _fromEnd(_twoWords);

  /// The word before the last, or the empty text where there is none.
  String get beforeLast => _fromEnd(_twoWords, leaving: 1);

  /// The two words before the last joined by a space, or the empty text
  /// where there are fewer.
  String get twoBeforeLast => _fromEnd(_threeWords, leaving: 1);

  /// The words from the [count]th last on, but the last [leaving], joined
  /// by a space; the empty text for a name of fewer than [count].
  String _fromEnd(int count, {int leaving = 0}) => words.length < count
      ? ''
      : words.sublist(words.length - count, words.length - leaving).join(' ');
}

const _twoWords = 2;
const _threeWords = 3;

/// A word of a name: a run of capitals that no lower-case letter follows,
/// a capital and the lower-case letters after it, or a run of lower-case
/// letters.
final _word = RegExp('[A-Z]+(?![a-z])|[A-Z][a-z]*|[a-z]+');

/// What a credential name names, in words for a message: `a password`.
/// `null` where [name] is no credential name.
///
/// A credential name is a name whose last word is a word of a secret that
/// proves who someone is or what they may do: `password`, `passwd`, `pwd`,
/// `passphrase`, `passcode`, `pin`, `otp`, `secret`, `token`, `credential`
/// or `credentials`, `apikey`; or whose last two words are those of a key:
/// `api key`, `private key`, `secret key`, `access key`, `signing key`,
/// `encryption key`, `master key`, or `session id`.
///
/// A `token` that names no secret is none: one of the push messages of a
/// device (after `fcm`, `push`, `device`, `apns`, `registration`,
/// `messaging` or `notification`), one that marks a page of results (after
/// `page`, `next page` or `continuation`), one of a synchronisation (after
/// `sync`) and one that cancels a request (after `cancel`).
String? credentialKindOf(String name) {
  final words = NameWords.of(name);
  final ofTwo = _keyKinds[words.lastTwo];
  if (ofTwo != null) return ofTwo;
  final kind = _wordKinds[words.last];
  if (kind == null) return null;
  if (words.last == 'token' &&
      (_tokensOfNoSecret.contains(words.beforeLast) ||
          _tokensOfNoSecret.contains(words.twoBeforeLast))) {
    return null;
  }
  return kind;
}

/// Whether [name] is a credential name, as [credentialKindOf] reads it.
bool isCredentialName(String name) => credentialKindOf(name) != null;

/// Whether [name] names a value that has to stay secret, as
/// [secretValueKindOf] reads it.
bool isSecretValueName(String name) => secretValueKindOf(name) != null;

/// What a name of a value that has to stay secret names, in words for a
/// message: `a nonce`. `null` where [name] names no such value.
///
/// Such a name is a credential name, whose kind is [credentialKindOf]'s,
/// or a name whose last word is `nonce`, `salt`, `iv` or `verifier`, or
/// whose last two words are `session id`, `invite code`, `reset code` or
/// `verification code`.
String? secretValueKindOf(String name) {
  final kind = credentialKindOf(name);
  if (kind != null) return kind;
  final words = NameWords.of(name);
  return _secretValuePairs[words.lastTwo] ?? _secretValueWords[words.last];
}

/// The last words of a credential name, with what each names.
const _wordKinds = {
  'password': 'a password',
  'passwd': 'a password',
  'pwd': 'a password',
  'passphrase': 'a passphrase',
  'passcode': 'a passcode',
  'pin': 'a PIN',
  'otp': 'a one-time password',
  'secret': 'a secret',
  'token': 'a token',
  'credential': 'a credential',
  'credentials': 'credentials',
  'apikey': 'an API key',
};

/// The last two words of a credential name, with what each names.
const _keyKinds = {
  'api key': 'an API key',
  'private key': 'a private key',
  'secret key': 'a secret key',
  'access key': 'an access key',
  'signing key': 'a signing key',
  'encryption key': 'an encryption key',
  'master key': 'a master key',
  'session id': 'a session ID',
};

/// The words before `token` that make it name no secret, one word or two.
const _tokensOfNoSecret = {
  'fcm',
  'push',
  'device',
  'apns',
  'registration',
  'messaging',
  'notification',
  'page',
  'next page',
  'continuation',
  'sync',
  'cancel',
};

/// The last words of a name of a value that has to stay secret and is no
/// credential, with what each names.
const _secretValueWords = {
  'nonce': 'a nonce',
  'salt': 'a salt',
  'iv': 'an initialization vector',
  'verifier': 'a verifier',
};

/// The last two words of a name of a value that has to stay secret and is
/// no credential, with what each names.
const _secretValuePairs = {
  'session id': 'a session ID',
  'invite code': 'an invite code',
  'reset code': 'a reset code',
  'verification code': 'a verification code',
};
