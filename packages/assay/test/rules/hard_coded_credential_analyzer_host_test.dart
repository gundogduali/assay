import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// [part] repeated to [length] characters.
String _filled(String part, int length) =>
    (part * (length ~/ part.length + 1)).substring(0, length);

/// The analyzer-host tests of `hard_coded_credential`: a part of the places
/// of its own-harness tests in the `assay_cli` package. The credentials of
/// a provider's shape are made at run time from their parts, so that no
/// source of the repository holds one.
void main() {
  const rule = HardCodedCredential();
  const withPackages = ResolvedAgainst(usesFlutter: true);
  final githubToken = ['gh', 'p_', _filled('aB3dE', 36)].join();
  final googleKey = ['AI', 'za', _filled('Sy9_-x', 35)].join();
  final certificatePin = ['sha', '256/', _filled('k3Xn+/Y', 43), '='].join();

  group('hard_coded_credential in the analyzer host', () {
    test(
      'reports a text of a credential shape, a secret-like value bound to '
      'a credential name, a bearer token and the material of a key',
      () async {
        final source =
            '''
import 'package:encrypt/encrypt.dart';

const deployment = '$githubToken';
const adminPassword = 'hunter22';
const headers = {'Authorization': 'Bearer Zt9vQx2LmRk3y'};
final key = Key.fromUtf8('my 32 length key................');
''';
        await inAnalyzerHost(
          rule,
          (host) => host.assertViolations(source, [
            rangeOfText(source, "'$githubToken'"),
            rangeOfText(source, "'hunter22'"),
            rangeOfText(source, "'Bearer Zt9vQx2LmRk3y'"),
            rangeOfText(source, "'my 32 length key................'"),
          ]),
          against: withPackages,
        );
      },
    );

    test('is silent for a key that is public by design, a value that fails '
        'the test of a secret, the name of a key in camelCase and a label of '
        'one word, the pin of a certificate, a random key, a name of no '
        'credential and debug-only code', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:encrypt/encrypt.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

const apiKey = '$googleKey';
const forgotPassword = '/forgot-password';
const kAuthToken = 'auth_token';
const accessToken = 'userAccessTokenKey';
const confirmPassword = 'Passwortbestätigung';
const certificatePin = '$certificatePin';
const passwordHint = 'Min8chars1';
final key = Key.fromLength(32);

void login({String? password}) {
  if (kDebugMode) login(password: 'hunter22');
}
''', []),
        against: withPackages,
      );
    });
  });
}
