import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = WeakHashForSecret();

  /// The project of every test uses the stand-in packages, crypto among
  /// them, and Flutter, for the constants of the build modes.
  const withPackages = Placed(usesFlutter: true);

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of a text not reported before it.
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Placed placed = withPackages,
  }) async {
    final seen = <String, int>{};
    expect(await violationsOf(rule, source, placed: placed), [
      for (final text in texts)
        isViolationOf(
          rule.name,
          rangeOfText(
            source,
            text,
            occurrence: seen.update(text, (n) => n + 1, ifAbsent: () => 0),
          ),
        ),
    ]);
  }

  group('weak_hash_for_secret declares', () {
    test('that it is an advisory Dart rule whose lowest preset is '
        'recommended, without a fix and a rule parameter of its own, of the '
        'security class of a broken hash', () {
      expect(rule.name, 'weak_hash_for_secret');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.security,
        const SecurityClass([328, 916], MobileRisk.m10, 5.3),
      );
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('weak_hash_for_secret reports', () {
    test('MD5 of the bytes of a password, at the call, with a message that '
        'names the hash and what it protects', () async {
      const source = '''
import 'dart:convert';

import 'package:crypto/crypto.dart';

String stored(String password) =>
    md5.convert(utf8.encode(password)).toString();
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'md5.convert(utf8.encode(password))'),
        ),
      ]);
      expect(
        violations.single.message,
        'MD5 is broken for security use, and this hash protects a password.',
      );
    });

    test('an input made from a credential by interpolation, a +, its code '
        'units, and bytes read by a credential name, through a prefix of '
        'the import', () async {
      const source = r'''
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

class User {
  String? pin;
}

List<crypto.Digest> hashes(
  User user,
  String salt,
  String apiKey,
  Uint8List secret,
) => [
  crypto.sha1.convert(utf8.encode('$salt${user.pin}')),
  crypto.md5.convert(utf8.encode(salt + apiKey)),
  crypto.sha1.convert(apiKey.codeUnits),
  crypto.md5.convert(secret),
];
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(
            source,
            r"crypto.sha1.convert(utf8.encode('$salt${user.pin}'))",
          ),
        ),
        isViolationOf(
          rule.name,
          rangeOfText(source, 'crypto.md5.convert(utf8.encode(salt + apiKey))'),
        ),
        isViolationOf(
          rule.name,
          rangeOfText(source, 'crypto.sha1.convert(apiKey.codeUnits)'),
        ),
        isViolationOf(
          rule.name,
          rangeOfText(source, 'crypto.md5.convert(secret)'),
        ),
      ]);
      expect(violations.map((violation) => violation.message), [
        'SHA-1 is broken for security use, and this hash protects a PIN.',
        'MD5 is broken for security use, and this hash protects an API key.',
        'SHA-1 is broken for security use, and this hash protects an API '
            'key.',
        'MD5 is broken for security use, and this hash protects a secret.',
      ]);
    });

    test('a digest bound to the name of a credential or of a signature, or '
        'returned by a function of such a name', () async {
      await expectReported(
        '''
import 'dart:convert';

import 'package:crypto/crypto.dart';

class Account {
  String? passwordHash;
}

void save(
  Account account,
  String input,
  void Function({required String signature}) send,
) {
  final digest = md5.convert(utf8.encode(input));
  account.passwordHash = digest.toString();
  send(signature: sha1.convert(utf8.encode(input)).toString());
}

String hashPassword(String input) =>
    md5.convert(utf8.encode(input)).toString();

Stream<Digest> tokenDigest(Stream<List<int>> input) => md5.bind(input);

final hashedPassword = sha1.convert(utf8.encode('seed')).toString();
''',
        [
          'md5.convert(utf8.encode(input))',
          'sha1.convert(utf8.encode(input))',
          'md5.convert(utf8.encode(input))',
          'md5.bind(input)',
          "sha1.convert(utf8.encode('seed'))",
        ],
      );
    });
  });

  group('weak_hash_for_secret is silent', () {
    test('for a checksum, the key of a cache, the hash of an e-mail address '
        'and an ETag', () async {
      await expectReported(r'''
import 'dart:convert';

import 'package:crypto/crypto.dart';

String checksum(List<int> bytes) => md5.convert(bytes).toString();

String cacheKey(String url) => md5.convert(utf8.encode(url)).toString();

String avatar(String email) =>
    md5.convert(utf8.encode(email.trim().toLowerCase())).toString();

final etag = sha1.convert(utf8.encode('body')).toString();

String tokenCount(String body) => '${md5.convert(utf8.encode(body))}';
''', []);
    });

    test('for an HMAC of MD5 or SHA-1, and for SHA-256', () async {
      await expectReported('''
import 'dart:convert';

import 'package:crypto/crypto.dart';

Digest sign(List<int> key, String token) =>
    Hmac(sha1, key).convert(utf8.encode(token));

Digest mac(List<int> key, String password) =>
    Hmac(md5, key).convert(utf8.encode(password));

String stored(String password) =>
    sha256.convert(utf8.encode(password)).toString();
''', []);
    });

    test('for a hash of a credential handed to project code first', () async {
      await expectReported('''
import 'package:crypto/crypto.dart';

List<int> _bytesOf(String text) => text.codeUnits;

Digest stored(String password) => md5.convert(_bytesOf(password));
''', []);
    });

    test('in debug-only code', () async {
      await expectReported('''
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

void trace(String password, void Function(Object) send) {
  if (kDebugMode) send(md5.convert(utf8.encode(password)));
}
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        '''
import 'dart:convert';

import 'package:crypto/crypto.dart';

String stored(String password) =>
    md5.convert(utf8.encode(password)).toString();
''',
        [],
        placed: const Placed(path: 'test/hash_test.dart', usesFlutter: true),
      );
    });
  });
}
