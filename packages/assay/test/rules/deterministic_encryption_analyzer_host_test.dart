import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `deterministic_encryption`: a part of the
/// places of its own-harness tests in the `assay_cli` package. The project
/// uses the stand-in packages, which give the mock SDK a list of bytes.
void main() {
  const rule = DeterministicEncryption();
  const withPackages = ResolvedAgainst(usesFlutter: true);

  group('deterministic_encryption in the analyzer host', () {
    test('reports the mode ECB of AES and a fixed vector, given where it is '
        'made or held by a final local, once at its initializer', () async {
      const source = '''
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';

List<Object> seal(Key key, Encrypter encrypter, String a, String b) {
  final iv = IV.fromLength(16);
  return [
    AES(key, mode: AESMode.ecb),
    encrypter.encrypt(a, iv: iv),
    encrypter.encrypt(b, iv: iv),
    encrypter.encrypt(a, iv: IV(Uint8List(16))),
  ];
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'IV.fromLength(16)'),
          rangeOfText(source, 'AESMode.ecb'),
          rangeOfText(source, 'IV(Uint8List(16))'),
        ]),
        against: withPackages,
      );
    });

    test('is silent for a vector from a secure random generator, the vector '
        'of an encrypter of Fernet, decryption and debug-only code', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:encrypt/encrypt.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

String open(Key key, Encrypter encrypter, Encrypted sealed) {
  encrypter.encrypt('text', iv: IV.fromSecureRandom(16));
  Encrypter(Fernet(key)).encrypt('text', iv: IV.fromLength(16));
  if (kDebugMode) encrypter.encrypt('text', iv: IV.fromLength(16));
  return encrypter.decrypt(sealed, iv: IV.fromLength(16));
}
''', []),
        against: withPackages,
      );
    });
  });
}
