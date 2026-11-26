import 'package:assay/assay.dart';
import 'package:assay_cli/src/project_files/project_file_analysis.dart';
import 'package:meta/meta.dart';

/// One secret that `secret_in_shipped_file` found in the text of a file:
/// where it stands, what it is and the name it is bound to, never what it
/// is made of.
@immutable
final class ShippedSecret {
  /// Creates the secret that stands from [start] up to [end] of the text,
  /// of [kind], bound to [boundTo] where a name binds it, at [place].
  const ShippedSecret({
    required this.start,
    required this.end,
    required this.kind,
    this.boundTo,
    this.inAddress = false,
    this.place = '',
  });

  /// Where the secret starts in the text, as an offset.
  final int start;

  /// Where the secret ends in the text, as an offset past its last
  /// character.
  final int end;

  /// What the secret is, in words for a message: `a GitHub token`, `a
  /// password`.
  final String kind;

  /// The name of the key that binds the secret, such as `API_SECRET`, or
  /// `null` for a secret found by its shape or in an address.
  final String? boundTo;

  /// Whether the secret is the password in the address of a URL.
  final bool inAddress;

  /// Where the secret stands by what holds it, as its result names it (see
  /// [ProjectFileFinding.place]): the keys of a document down to its value,
  /// joined by `/`, as `service/apiSecret`, or the key of a line of keys;
  /// empty for a secret that the text gives by its shape or in an address.
  final String place;

  /// Whether the secret and [other] share a character of the text.
  bool overlaps(ShippedSecret other) => start < other.end && other.start < end;

  /// The secrets of [found], a list for each reader in the order the
  /// readers come first, without those that overlap a secret of a reader
  /// before: a text found by its shape and bound to a credential name is
  /// one secret, of its shape. They are in the order of their places.
  static List<ShippedSecret> firstOf(List<List<ShippedSecret>> found) {
    final kept = <ShippedSecret>[];
    for (final secret in found.expand((secrets) => secrets)) {
      if (!kept.any(secret.overlaps)) kept.add(secret);
    }
    return kept..sort((left, right) => left.start - right.start);
  }
}

/// The credentials of a shape that is secret by itself in [text], each at
/// the text of its shape: the shapes of the rules of security, a private
/// key over the lines it spans among them. A JSON web token that bears no
/// service role is none.
List<ShippedSecret> credentialsOfShapeIn(String text) {
  final found = <ShippedSecret>[];
  for (final (shape, pattern) in _shapes) {
    for (final match in pattern.allMatches(text)) {
      if (credentialShapeIn(match[0] ?? '') == null) continue;
      found.add(
        ShippedSecret(start: match.start, end: match.end, kind: shape.kind),
      );
    }
  }
  return ShippedSecret.firstOf([found]);
}

/// The shapes of credentials, compiled.
final List<(CredentialShape, RegExp)> _shapes = [
  for (final shape in credentialShapes) (shape, RegExp(shape.pattern)),
];

/// The passwords in the addresses of URLs in [text], each at the password:
/// `s3cret` in `https://reader:s3cret@pub.example.org`. An address with a
/// user and no password, as the address of a project of Sentry has, holds
/// none, and neither does one whose password does not look like a secret:
/// one filled in where it is used (`${TOKEN}`), the user's name again, or
/// a placeholder.
List<ShippedSecret> passwordsInAddressesIn(String text) => [
  for (final match in _address.allMatches(text))
    if ((match[1], match[2]) case (final user?, final password?))
      if (looksLikeSecretValue(password, name: user))
        _passwordOf(match, password),
];

/// An address of a URL with a user and a password before its host: the
/// scheme, `://`, the user, which may be empty, `:`, the password and `@`.
final _address = RegExp(
  r'''[A-Za-z][A-Za-z0-9+.-]*://([^\s/?#@:'"<>\\]*):([^\s/?#@'"<>\\]+)@'''
  r'''[^\s/?#@'"<>\\]''',
);

/// The secret that [password] is in [match], an address that [_address]
/// matches: it starts after the `:` that follows the user.
ShippedSecret _passwordOf(RegExpMatch match, String password) {
  final address = match[0] ?? '';
  final start =
      match.start +
      address.indexOf(':', address.indexOf('://') + '://'.length) +
      1;
  return ShippedSecret(
    start: start,
    end: start + password.length,
    kind: 'a password',
    inAddress: true,
  );
}

/// The secret-like values bound to a credential name in [text], a file of
/// lines of `KEY=value`, as a `.env`, a `.properties` or an `.ini` file
/// writes them, each at its value with the quotes around it: `export
/// KEY=value`, `key = 'value'` and `key: value` are read; a line that
/// starts with `#`, `;` or `!` is a comment, one in brackets the name of
/// a section, and a value that no quote starts ends before a `#` or `;`
/// that follows white space.
List<ShippedSecret> boundInLines(String text) => [
  for (final match in _keyAndValue.allMatches(text))
    if ((match[1], match[2]) case (final name?, final rest?))
      if (credentialKindOf(name) case final kind?)
        if (_valueIn(rest) case (final value, final length))
          if (looksLikeSecretValue(value, name: name))
            ShippedSecret(
              start: match.end - rest.length,
              end: match.end - rest.length + length,
              kind: kind,
              boundTo: name,
              place: name,
            ),
];

/// A line of a key and its value: white space, `export` and white space
/// where it is written, the key, `=` or `:` with white space around it,
/// and the rest of the line.
final _keyAndValue = RegExp(
  r'^[ \t]*(?:export[ \t]+)?([A-Za-z_][A-Za-z0-9_.-]*)[ \t]*[=:][ \t]*(.*)$',
  multiLine: true,
);

/// The value that [written], the rest of a line after its key, holds,
/// without its quotes, and how long it is as written, with them: a value
/// stands at the start of [written].
(String, int) _valueIn(String written) {
  final quote = written.isEmpty ? '' : written[0];
  if (quote == '"' || quote == "'") {
    final closing = written.indexOf(quote, 1);
    if (closing > 0) return (written.substring(1, closing), closing + 1);
  }
  final comment = _inlineComment.firstMatch(written)?.start ?? written.length;
  final value = written.substring(0, comment).trimRight();
  return (value, value.length);
}

/// A comment at the end of a line: `#` or `;` after white space.
final _inlineComment = RegExp(r'[ \t][#;]');
