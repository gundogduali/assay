/// What the rules of security read from a text: whether it holds a
/// credential of a shape that is secret by itself, whether it is a key that
/// is public by design, and whether it looks like a secret value at all.
library;

import 'dart:convert';

import 'package:assay/src/rules/credential_names.dart';

/// A format of credential that is secret by itself, wherever it is
/// written: the format of a provider's tokens, of a key or of a URL that
/// carries its own secret.
final class CredentialShape {
  /// Creates the shape of [kind], whose text [pattern] matches.
  const CredentialShape(this.kind, this.pattern);

  /// What a text of this shape is, in words for a message: `a GitHub
  /// token`.
  final String kind;

  /// The regular expression a text of this shape matches, somewhere in a
  /// longer text.
  final String pattern;
}

/// Five dashes, the border of the first and the last line of a key in the
/// PEM format. The table writes it apart from the words of those lines, so
/// that its own source holds no line of a key.
const _dashes = '-----';

/// The words before `PRIVATE KEY` in the first and the last line of a
/// private key in the PEM format, where there are any.
const _pemKind = '(?:(?:RSA|EC|DSA|OPENSSH|ENCRYPTED) )?';

/// No letter, digit, underscore or dash before a match.
const _start = '(?<![A-Za-z0-9_-])';

/// No letter, digit, underscore or dash after a match.
const _end = '(?![A-Za-z0-9_-])';

/// A JSON web token: three parts of base64url, the first two of JSON.
const _jsonWebToken = r'eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*';

/// The shapes of credentials that are secret by themselves. A JSON web
/// token is one only where its payload says that it bears the service role
/// of Supabase, a key that bypasses every rule of the database.
const List<CredentialShape> credentialShapes = [
  CredentialShape(
    'a private key',
    '$_dashes'
        'BEGIN ${_pemKind}PRIVATE KEY$_dashes'
        r'[\sA-Za-z0-9+/=:,-]{16,}?'
        '$_dashes'
        'END ${_pemKind}PRIVATE KEY$_dashes',
  ),
  CredentialShape(
    'a GitHub token',
    '$_start(?:gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{82})$_end',
  ),
  CredentialShape('a GitLab token', '${_start}glpat-[A-Za-z0-9_-]{20,}'),
  CredentialShape('a Slack token', '${_start}xox[abposr]-[A-Za-z0-9-]{10,}'),
  CredentialShape(
    'a Slack webhook URL',
    r'https://hooks\.slack\.com/services/T[A-Z0-9]{6,}/B[A-Z0-9]{6,}/'
        '[A-Za-z0-9]{20,}',
  ),
  CredentialShape(
    'a Discord webhook URL',
    r'https://(?:ptb\.|canary\.)?discord(?:app)?\.com/api/webhooks/'
        '[0-9]{17,20}/[A-Za-z0-9_-]{60,}',
  ),
  CredentialShape(
    'a Stripe secret key',
    '$_start(?:sk|rk)_live_[A-Za-z0-9]{24,}',
  ),
  CredentialShape(
    'a Google OAuth client secret',
    '${_start}GOCSPX-[A-Za-z0-9_-]{28}$_end',
  ),
  CredentialShape(
    'a Firebase Cloud Messaging server key',
    '${_start}AAAA[A-Za-z0-9_-]{7}:[A-Za-z0-9_-]{140}$_end',
  ),
  CredentialShape('an OpenAI API key', '${_start}sk-proj-[A-Za-z0-9_-]{20,}'),
  CredentialShape('an Anthropic API key', '${_start}sk-ant-[A-Za-z0-9_-]{20,}'),
  CredentialShape(
    'a SendGrid API key',
    r'(?<![A-Za-z0-9_-])SG\.[A-Za-z0-9_-]{22}\.[A-Za-z0-9_-]{43}'
        '$_end',
  ),
  CredentialShape('an npm token', '${_start}npm_[A-Za-z0-9]{36}$_end'),
  CredentialShape(
    'a PyPI token',
    '${_start}pypi-AgEIcHlwaS5vcmc[A-Za-z0-9_-]{50,}',
  ),
  CredentialShape(
    'a Shopify token',
    '${_start}shp(?:at|ss|ca|pa)_[a-fA-F0-9]{32}$_end',
  ),
  CredentialShape('a Square secret', '${_start}sq0csp-[A-Za-z0-9_-]{43}$_end'),
  CredentialShape(
    'a Telegram bot token',
    '(?<![A-Za-z0-9_:-])[0-9]{8,10}:AA[A-Za-z0-9_-]{33}$_end',
  ),
  CredentialShape('a Hugging Face token', '${_start}hf_[A-Za-z0-9]{34}$_end'),
  _serviceRoleKey,
];

/// The shape of a JSON web token, which is a credential only where it
/// bears the service role.
const _serviceRoleKey = CredentialShape(
  'a Supabase service-role key',
  '$_start$_jsonWebToken',
);

/// The shapes of [credentialShapes], compiled.
final List<(CredentialShape, RegExp)> _compiledShapes = [
  for (final shape in credentialShapes) (shape, RegExp(shape.pattern)),
];

/// The shape of the first credential that [text] holds, in the order of
/// [credentialShapes], or `null` where it holds none.
CredentialShape? credentialShapeIn(String text) {
  for (final (shape, pattern) in _compiledShapes) {
    for (final match in pattern.allMatches(text)) {
      if (identical(shape, _serviceRoleKey) &&
          !_bearsServiceRole(match[0] ?? '')) {
        continue;
      }
      return shape;
    }
  }
  return null;
}

/// Whether the payload of the JSON web token [token] says that it bears
/// the service role.
bool _bearsServiceRole(String token) {
  final parts = token.split('.');
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
      allowMalformed: true,
    );
    return _serviceRole.hasMatch(payload);
  } on FormatException {
    return false;
  }
}

final _serviceRole = RegExp(r'"role"\s*:\s*"service_role"');

/// The shapes of keys that are public by design: a client puts them into
/// every copy of the app, and what they open is guarded elsewhere. Each
/// matches a whole text.
final _publicKeys = [
  // An API key of Google, the one of a Firebase app among them: 39
  // characters, or more where an example runs it on.
  RegExp(r'^AIza[0-9A-Za-z_-]{35,}$'),
  // A publishable key of Stripe.
  RegExp(r'^pk_(?:live|test)_[0-9A-Za-z]+$'),
  // A public key of the SDK of RevenueCat, for each store.
  RegExp(r'^(?:appl|goog|amzn|strp)_[0-9A-Za-z]+$'),
  // A public access token of Mapbox.
  RegExp(r'^pk\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$'),
  // A project token of PostHog, which its documentation says may be
  // public; its personal API keys begin with phx_.
  RegExp(r'^phc_[0-9A-Za-z]+$'),
  // The pin of a certificate: the SHA-256 of its public key in base64.
  RegExp(r'^sha256/[A-Za-z0-9+/]{43}=$'),
];

/// Whether [text] is a key that is public by design: an API key of Google,
/// such as the one of a Firebase app; a publishable key of Stripe; a public
/// key of RevenueCat's SDK; a public access token of Mapbox; a project
/// token of PostHog; the pin of a certificate, `sha256/` and the digest of
/// its public key in base64; or a JSON web token that bears no service
/// role, such as the anonymous key of Supabase.
bool isPublicKey(String text) =>
    _publicKeys.any((key) => key.hasMatch(text)) ||
    (_wholeJsonWebToken.hasMatch(text) && !_bearsServiceRole(text));

final _wholeJsonWebToken = RegExp('^$_jsonWebToken\$');

/// The fewest characters of a secret value.
const _shortest = 8;

/// The most characters of a secret value.
const _longest = 1000;

/// The fewest characters of a secret value without a digit.
const _shortestWithoutDigit = 16;

/// Whether [value], a text bound to the name [name], looks like a secret:
/// it is of 8 to 1000 characters without white space; it is no template
/// (`$`, `{{`, `%s`), no regular expression (a backslash, a class of
/// characters in brackets), no URL, no path, no e-mail address, no file
/// name and no dotted identifier; it is no name of a key (lower-case words
/// joined by `_`, `-` or `.`, upper-case words joined by `_`, or letters
/// whose capitals each begin a word, as in camelCase and PascalCase:
/// `userAccessTokenKey`), no label of one word in a natural language
/// (letters, one of them no letter of ASCII, as `Passwortbestätigung`),
/// either of those with or without a final `?`, `!`, `.` or `:`, and
/// neither [name] nor a word of it; it holds no word of a placeholder
/// (`your`, `xxx`, `example`, `sample`, `dummy`, `placeholder`,
/// `changeme`, `todo`, `fixme`, `insert`, `replace`, `redacted`, `***`)
/// and is not one character repeated; it holds a digit, or is of 16
/// characters or more with letters of both cases or the punctuation of
/// base64; and it is no key that is public by design.
bool looksLikeSecretValue(String value, {required String name}) =>
    value.length >= _shortest &&
    value.length <= _longest &&
    !_whiteSpace.hasMatch(value) &&
    !_isNoSecretByForm(value) &&
    !_isNameOrWordOf(value, name) &&
    !_holdsPlaceholder(value) &&
    _isVaried(value) &&
    !isPublicKey(value);

/// Whether [value] holds a digit, or is long and holds letters of both
/// cases or the punctuation of base64.
bool _isVaried(String value) =>
    _digit.hasMatch(value) ||
    (value.length >= _shortestWithoutDigit &&
        ((_lower.hasMatch(value) && _upper.hasMatch(value)) ||
            _base64Punctuation.hasMatch(value)));

/// Whether [value] has a form that no secret has: a template, a regular
/// expression, a URL, a path, an e-mail address, a file name, a dotted
/// identifier, the name of a key or a label of one word.
bool _isNoSecretByForm(String value) =>
    _template.hasMatch(value) ||
    _pattern.hasMatch(value) ||
    value.contains('://') ||
    value.startsWith('www.') ||
    _path.hasMatch(value) ||
    _email.hasMatch(value) ||
    _dotted.hasMatch(value) ||
    _isNameOrLabel(value);

/// Whether [value] is the name of a key or a label of one word in a
/// natural language.
bool _isNameOrLabel(String value) =>
    _keyName.hasMatch(value) ||
    _wordsOfName.hasMatch(value) ||
    (_wordOfText.hasMatch(value) && _beyondAscii.hasMatch(value));

bool _isNameOrWordOf(String value, String name) {
  final lower = value.toLowerCase();
  return lower == name.toLowerCase() ||
      NameWords.of(name).words.contains(lower);
}

bool _holdsPlaceholder(String value) {
  final lower = value.toLowerCase();
  return _placeholders.any(lower.contains) ||
      value.split('').toSet().length == 1;
}

final _whiteSpace = RegExp(r'\s');

/// A template: a value put in at run time, by interpolation or a format.
final _template = RegExp(r'\$|\{\{|%[s@d]');

/// A regular expression: an escape of a backslash, or a class of
/// characters in brackets.
final _pattern = RegExp(r'\\|\[[^\]]*\]');

/// A path: from a root, the current directory or home, or names in lower
/// case joined by slashes.
final _path = RegExp(
  r'^(?:\.{0,2}/|~/|\\)'
  r'|^[a-z0-9_.-]+(?:/[a-z0-9_.-]+)+/?$',
);

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$');

/// A dotted identifier, or the name of a file with its extension.
final _dotted = RegExp(
  r'^(?:[A-Za-z_][\w-]*(?:\.[A-Za-z_][\w-]*)+'
  r'|[\w-]+(?:\.[\w-]+)*\.[A-Za-z]{1,5})$',
);

/// The name of a key: words in lower case joined by `_`, `-` or `.`, or
/// words in upper case joined by `_`; a word but the first may be a
/// number.
final _keyName = RegExp(
  r'^(?:[a-z]+[0-9]*(?:[_.-][a-z0-9]+)+|[A-Z]+[0-9]*(?:_[A-Z0-9]+)+)$',
);

/// Letters whose capitals each begin a word of lower-case letters, as a
/// name in camelCase or PascalCase is written, with or without a final
/// mark: `userAccessTokenKey`, `Passwortvergessen?`.
final _wordsOfName = RegExp(
  r'^\p{Lu}?\p{Ll}+(?:\p{Lu}\p{Ll}+)*[?!.:]?$',
  unicode: true,
);

/// Letters, or words of letters joined by a hyphen or an apostrophe, with
/// or without a final mark: one word of a text in a natural language, where
/// a letter of it is no letter of ASCII.
final _wordOfText = RegExp(
  r"^[\p{L}\p{M}]+(?:['\u2019-][\p{L}\p{M}]+)*[?!.:]?$",
  unicode: true,
);

/// A character beyond ASCII.
final _beyondAscii = RegExp(r'[^\x00-\x7F]');

final _digit = RegExp('[0-9]');
final _lower = RegExp('[a-z]');
final _upper = RegExp('[A-Z]');
final _base64Punctuation = RegExp('[+/=]');

/// The words of a placeholder, in lower case.
const _placeholders = [
  'your',
  'xxx',
  'example',
  'sample',
  'dummy',
  'placeholder',
  'changeme',
  'todo',
  'fixme',
  'insert',
  'replace',
  'redacted',
  '***',
];
