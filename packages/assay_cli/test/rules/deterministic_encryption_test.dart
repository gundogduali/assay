import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = DeterministicEncryption();

  /// The project of every test uses the stand-in packages: encrypt and
  /// Flutter's build modes.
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

  group('deterministic_encryption declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its own, '
        'of the security class of a broken or risky use of cryptography', () {
      expect(rule.name, 'deterministic_encryption');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.security,
        const SecurityClass([327, 1204], MobileRisk.m10, 7),
      );
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('deterministic_encryption reports', () {
    test('the mode ECB of AES, with its own message, and no vector of an '
        'encrypter of it', () async {
      const source = '''
import 'package:encrypt/encrypt.dart';

Encrypted seal(Key key, String text) {
  final encrypter = Encrypter(AES(key, mode: AESMode.ecb));
  return encrypter.encrypt(text, iv: IV.fromLength(16));
}
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'AESMode.ecb')),
      ]);
      expect(
        violations.single.message,
        'ECB encrypts equal blocks to equal blocks, so the ciphertext shows '
        'the patterns of the text.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'a fixed vector given to encrypt or encryptBytes, of zeros, of a '
      'literal text or of literal bytes, with the message of the rule',
      () async {
        const source = '''
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';

List<Encrypted> seal(Encrypter encrypter, String text, List<int> bytes) => [
  encrypter.encrypt(text, iv: IV.fromLength(16)),
  encrypter.encrypt(text, iv: IV.allZerosOfLength(16)),
  encrypter.encryptBytes(bytes, iv: IV(Uint8List(16))),
  encrypter.encrypt(text, iv: IV.fromUtf8('0123456789abcdef')),
  encrypter.encrypt(text, iv: IV.fromBase64('AAECAwQFBgcICQoLDA0ODw==')),
  encrypter.encrypt(text, iv: IV(Uint8List.fromList([1, 2, 3, 4]))),
];
''';
        await expectReported(source, [
          'IV.fromLength(16)',
          'IV.allZerosOfLength(16)',
          'IV(Uint8List(16))',
          "IV.fromUtf8('0123456789abcdef')",
          "IV.fromBase64('AAECAwQFBgcICQoLDA0ODw==')",
          'IV(Uint8List.fromList([1, 2, 3, 4]))',
        ]);
        final violations = await violationsOf(
          rule,
          source,
          placed: withPackages,
        );
        expect(violations.first.message, rule.message);
      },
    );

    test('a fixed vector held by a final local, a field or a variable at the '
        'top level of the same file, once at its initializer', () async {
      await expectReported(
        '''
import 'package:encrypt/encrypt.dart';

final _shared = IV.fromUtf8('0123456789abcdef');

class Vault {
  Vault(this.encrypter);

  static final _fixed = IV.allZerosOfLength(16);

  final Encrypter encrypter;

  List<Encrypted> seal(String a, String b) {
    final iv = IV.fromLength(16);
    return [
      encrypter.encrypt(a, iv: iv),
      encrypter.encrypt(b, iv: iv),
      encrypter.encrypt(a, iv: _fixed),
      encrypter.encrypt(a, iv: _shared),
      encrypter.encrypt(b, iv: _shared),
    ];
  }
}
''',
        [
          "IV.fromUtf8('0123456789abcdef')",
          'IV.allZerosOfLength(16)',
          'IV.fromLength(16)',
        ],
      );
    });

    test('the mode ECB written as a shorthand', () async {
      await expectReported(
        '''
import 'package:encrypt/encrypt.dart';

AES cipher(Key key) => AES(key, mode: .ecb);
''',
        ['.ecb'],
      );
    });
  });

  group('deterministic_encryption is silent', () {
    test('for a vector from a secure random generator or read from data, '
        'and for other modes of AES', () async {
      await expectReported('''
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';

List<Encrypted> seal(Key key, String text, IV given, Uint8List data) {
  final encrypter = Encrypter(AES(key, mode: AESMode.gcm));
  return [
    encrypter.encrypt(text, iv: IV.fromSecureRandom(16)),
    encrypter.encrypt(text, iv: given),
    encrypter.encrypt(text, iv: IV(data.sublist(0, 16))),
    Encrypter(AES(key)).encrypt(text, iv: IV.fromSecureRandom(16)),
  ];
}
''', []);
    });

    test(
      'for the vector of an encrypter of Fernet, and for decryption',
      () async {
        await expectReported('''
import 'package:encrypt/encrypt.dart';

String open(Key key, Encrypter encrypter, Encrypted sealed) {
  Encrypter(Fernet(key)).encrypt('text', iv: IV.fromLength(16));
  return encrypter.decrypt(sealed, iv: IV.fromLength(16));
}
''', []);
      },
    );

    test('in debug-only code', () async {
      await expectReported('''
import 'package:encrypt/encrypt.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

void seal(Key key, Encrypter encrypter) {
  if (kDebugMode) {
    AES(key, mode: AESMode.ecb);
    encrypter.encrypt('text', iv: IV.fromLength(16));
  }
}
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        '''
import 'package:encrypt/encrypt.dart';

Encrypted seal(Encrypter encrypter) =>
    encrypter.encrypt('text', iv: IV.fromLength(16));
''',
        [],
        placed: const Placed(path: 'test/seal_test.dart', usesFlutter: true),
      );
    });
  });
}
