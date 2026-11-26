import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `weak_hash_for_secret`: a part of the places
/// of its own-harness tests in the `assay_cli` package. The project uses
/// the stand-in packages, crypto among them, which give the mock SDK the
/// UTF-8 codec.
void main() {
  const rule = WeakHashForSecret();
  const withPackages = ResolvedAgainst(usesFlutter: true);

  group('weak_hash_for_secret in the analyzer host', () {
    test('reports MD5 of a password and SHA-1 whose digest is bound to the '
        'name of a credential, at the call', () async {
      const source = '''
import 'dart:convert';

import 'package:crypto/crypto.dart';

class Account {
  String? passwordHash;
}

String stored(String password) =>
    md5.convert(utf8.encode(password)).toString();

void save(Account account, String input) {
  account.passwordHash = sha1.convert(utf8.encode(input)).toString();
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'md5.convert(utf8.encode(password))'),
          rangeOfText(source, 'sha1.convert(utf8.encode(input))'),
        ]),
        against: withPackages,
      );
    });

    test('is silent for a checksum, an HMAC and SHA-256', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'dart:convert';

import 'package:crypto/crypto.dart';

String checksum(List<int> bytes) => md5.convert(bytes).toString();

Digest sign(List<int> key, String token) =>
    Hmac(sha1, key).convert(utf8.encode(token));

String stored(String password) =>
    sha256.convert(utf8.encode(password)).toString();
''', []),
        against: withPackages,
      );
    });
  });
}
