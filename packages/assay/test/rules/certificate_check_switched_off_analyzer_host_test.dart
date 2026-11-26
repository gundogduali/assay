import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `certificate_check_switched_off`: a part of
/// the places of its own-harness tests in the `assay_cli` package. The
/// project uses the stand-in packages, which give the mock SDK the client
/// of HTTP and the secure sockets.
void main() {
  const rule = CertificateCheckSwitchedOff();
  const withPackages = ResolvedAgainst(usesFlutter: true);

  group('certificate_check_switched_off in the analyzer host', () {
    test('reports a bad-certificate callback that returns true, set by an '
        'assignment and in a cascade, of a secure socket, and an error of '
        'TLS of a web view proceeded past', () async {
      const source = '''
import 'dart:io';

import 'package:webview_flutter/webview_flutter.dart';

class Trusting extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..badCertificateCallback = (cert, host, port) => true;
}

Future<void> connect(HttpClient client, String host) async {
  client.badCertificateCallback = (cert, host, port) => 1 == 1;
  await SecureSocket.connect(host, 443, onBadCertificate: (_) => true);
}

final lenient = NavigationDelegate(
  onSslAuthError: (error) => error.proceed(),
);
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, '(cert, host, port) => true'),
          rangeOfText(source, '(cert, host, port) => 1 == 1'),
          rangeOfText(source, '(_) => true'),
          rangeOfText(source, '(error) => error.proceed()'),
        ]),
        against: withPackages,
      );
    });

    test('is silent for a callback that reads its host, in debug-only code '
        'and for an error of TLS that is cancelled', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

void trust(HttpClient client) {
  client.badCertificateCallback = (cert, host, port) => host == 'proxy.lan';
  if (kDebugMode) {
    client.badCertificateCallback = (cert, host, port) => true;
  }
}

final strict = NavigationDelegate(onSslAuthError: (error) => error.cancel());
''', []),
        against: withPackages,
      );
    });
  });
}
