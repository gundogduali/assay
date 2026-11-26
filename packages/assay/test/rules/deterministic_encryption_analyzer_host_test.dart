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
        'made or held by a final local, once at its initializer, and a '
        'random vector of fromLength kept for the whole run by a variable at '
        'the top level', () async {
      const source = '''
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';

final _forTheRun = IV.fromLength(12);

List<Object> seal(Key key, Encrypter encrypter, String a, String b) {
  final iv = IV.allZerosOfLength(16);
  return [
    AES(key, mode: AESMode.ecb),
    encrypter.encrypt(a, iv: iv),
    encrypter.encrypt(b, iv: iv),
    encrypter.encrypt(a, iv: IV(Uint8List(16))),
    encrypter.encrypt(a, iv: _forTheRun),
  ];
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'IV.fromLength(12)'),
          rangeOfText(source, 'IV.allZerosOfLength(16)'),
          rangeOfText(source, 'AESMode.ecb'),
          rangeOfText(source, 'IV(Uint8List(16))'),
        ]),
        against: withPackages,
      );
    });

    test('is silent for a vector from a secure random generator, a random '
        'vector of fromLength given where it is made or kept by a local, the '
        'vector of an encrypter of Fernet, decryption and debug-only '
        'code', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:encrypt/encrypt.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

String open(Key key, Encrypter encrypter, Encrypted sealed) {
  final iv = IV.fromLength(16);
  encrypter.encrypt('text', iv: IV.fromSecureRandom(16));
  encrypter.encrypt('text', iv: IV.fromLength(16));
  encrypter.encrypt('text', iv: iv);
  Encrypter(Fernet(key)).encrypt('text', iv: IV.allZerosOfLength(16));
  if (kDebugMode) encrypter.encrypt('text', iv: IV.allZerosOfLength(16));
  return encrypter.decrypt(sealed, iv: IV.allZerosOfLength(16));
}
''', []),
        against: withPackages,
      );
    });
  });
}
