/// What the rules of security read from a name: its words, and whether it
/// names a credential or another value that has to stay secret.
library;

import 'dart:math';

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

  /// The [count] words before the last [leaving] words, joined by a
  /// space, or the empty text where there are fewer: the word before the
  /// last is `before(1)`.
  String before(int leaving, {int count = 1}) =>
      _fromEnd(leaving + count, leaving: leaving);

  /// The words from the [count]th last on, but the last [leaving], joined
  /// by a space; the empty text for a name of fewer than [count].
  String _fromEnd(int count, {int leaving = 0}) => words.length < count
      ? ''
      : words.sublist(words.length - count, words.length - leaving).join(' ');
}

const _twoWords = 2;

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
/// `sync`), one that cancels a request (after `cancel`) and the project
/// token of Mixpanel, which its documentation calls no secret value (after
/// `mixpanel` or `mixpanel project`). A `pin` of a certificate or of a
/// public key (after `certificate`, `cert`, `ssl`, `tls`, `spki` or
/// `public key`) is none: it names the server a connection may reach and
/// is public. An API key of search only (after `search` or `search only`)
/// is none: the search-only keys of the services of search, Algolia's
/// among them, are made for the code of a client.
String? credentialKindOf(String name) {
  final words = NameWords.of(name);
  final ofTwo = _keyKinds[words.lastTwo];
  if (ofTwo != null) {
    return words.lastTwo == 'api key' && _namesNoSecret(words, _searchKeys)
        ? null
        : ofTwo;
  }
  final kind = _wordKinds[words.last];
  if (kind == null) return null;
  final ofNoSecret = switch (words.last) {
    'token' => _tokensOfNoSecret,
    'pin' => _pinsOfNoSecret,
    _ => const <String>{},
  };
  return _namesNoSecret(words, ofNoSecret, leaving: 1) ? null : kind;
}

/// Whether the word or the two words of [words] before their last
/// [leaving] words are among [qualifiers], which make them name no
/// secret.
bool _namesNoSecret(
  NameWords words,
  Set<String> qualifiers, {
  int leaving = _twoWords,
}) =>
    qualifiers.contains(words.before(leaving)) ||
    qualifiers.contains(words.before(leaving, count: _twoWords));

/// Whether [name] names a token that is no secret, as [credentialKindOf]
/// reads one, whatever words follow it: a `token` of its words after a
/// word that makes it name none (`fcm_token`, `deviceToken`,
/// `push_token_key`, `next_page_token`).
bool namesTokenOfNoSecret(String name) {
  final words = NameWords.of(name).words;
  for (final (index, word) in words.indexed) {
    if (word != 'token') continue;
    final upTo = NameWords.of(words.sublist(0, index + 1).join('_'));
    if (_namesNoSecret(upTo, _tokensOfNoSecret, leaving: 1)) return true;
  }
  return false;
}

/// Whether [name] is a credential name, as [credentialKindOf] reads it.
bool isCredentialName(String name) => credentialKindOf(name) != null;

/// Whether [text] may hold a credential name, as [credentialKindOf] reads
/// one: one of the words that [NameWords] splits each run of letters of it
/// into is a word that a credential name ends with, or the first of the
/// two words a name of a key or of a session ID ends with. A text that
/// holds none holds no credential name anywhere, as a key of a document or
/// as a name in a line, though the letters of such a word may be in it
/// (`spinner`, `PINCODE`). It reads the text once, as fast as a megabyte in
/// a few milliseconds.
bool mayHoldCredentialName(String text) {
  var at = 0;
  while (at < text.length) {
    final end = _endOf(_isLetter, text, at, text.length);
    if (end > at && _lettersHoldCredentialWord(text, at, end)) return true;
    at = end > at ? end : at + 1;
  }
  return false;
}

/// Whether one of the words of the letters of [text] from [start] up to
/// [end] is a word of [mayHoldCredentialName].
bool _lettersHoldCredentialWord(String text, int start, int end) {
  var at = start;
  while (at < end) {
    final next = _endOfWord(text, at, end);
    final length = next - at;
    if (length >= _shortestWord &&
        length <= _longestWord &&
        _credentialWords.contains(text.substring(at, next).toLowerCase())) {
      return true;
    }
    at = next;
  }
  return false;
}

/// Where the word of a name that starts at [start] of [text] ends, in its
/// letters up to [end], as [NameWords] splits them: a run of lower-case
/// letters; a run of capitals that no lower-case letter follows; else a
/// run of capitals but the last, which starts the next word; else a
/// capital and the lower-case letters after it.
int _endOfWord(String text, int start, int end) {
  if (_isLower(text.codeUnitAt(start))) {
    return _endOf(_isLower, text, start, end);
  }
  final capitals = _endOf(_isUpper, text, start, end);
  if (capitals == end || !_isLower(text.codeUnitAt(capitals))) return capitals;
  if (capitals - 1 > start) return capitals - 1;
  return _endOf(_isLower, text, capitals, end);
}

/// Where the run of characters of [kind] of [text] that starts at [from]
/// ends, at [end] at the latest.
int _endOf(bool Function(int unit) kind, String text, int from, int end) {
  var at = from;
  while (at < end && kind(text.codeUnitAt(at))) {
    at++;
  }
  return at;
}

bool _isUpper(int unit) => unit >= _capitalA && unit <= _capitalZ;

bool _isLower(int unit) => unit >= _smallA && unit <= _smallZ;

/// The code unit of `A`.
const _capitalA = 0x41;

/// The code unit of `Z`.
const _capitalZ = 0x5A;

/// The code unit of `a`.
const _smallA = 0x61;

/// The code unit of `z`.
const _smallZ = 0x7A;

bool _isLetter(int unit) => _isUpper(unit) || _isLower(unit);

/// The words of [mayHoldCredentialName]: those a credential name ends
/// with, and the first of each two a name of a key or a session ID ends
/// with.
final Set<String> _credentialWords = {
  ..._wordKinds.keys,
  for (final pair in _keyKinds.keys) pair.split(' ').first,
};

/// The lengths of the shortest and the longest of [_credentialWords].
final int _shortestWord = _credentialWords
    .map((word) => word.length)
    .reduce(min);
final int _longestWord = _credentialWords
    .map((word) => word.length)
    .reduce(max);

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
  'mixpanel',
  'mixpanel project',
};

/// The words before `pin` that make it name no secret, one word or two.
const _pinsOfNoSecret = {
  'certificate',
  'cert',
  'ssl',
  'tls',
  'spki',
  'public key',
};

/// The words before `api key` that make it name no secret, one word or
/// two.
const _searchKeys = {'search', 'search only'};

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
