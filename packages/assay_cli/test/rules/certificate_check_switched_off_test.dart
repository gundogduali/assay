import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = CertificateCheckSwitchedOff();

  /// The project of every test uses the stand-in packages: dio and
  /// webview_flutter, and Flutter's build modes.
  const withPackages = Placed(usesFlutter: true);

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places, {
    Placed placed = withPackages,
  }) async {
    expect(await violationsOf(rule, source, placed: placed), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('certificate_check_switched_off declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its own, '
        'of the security class of an improper validation of a certificate', () {
      expect(rule.name, 'certificate_check_switched_off');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
      expect(rule.security, const SecurityClass([295], MobileRisk.m5, 8.1));
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('certificate_check_switched_off reports', () {
    test('the bad-certificate callback of an HttpClient that returns true, '
        'set by an assignment, at the callback, with the message of the '
        'rule', () async {
      const source = '''
import 'dart:io';

HttpClient trusting() {
  final client = HttpClient();
  client.badCertificateCallback = (cert, host, port) => true;
  return client;
}
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, '(cert, host, port) => true'),
        ),
      ]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the callback set in a cascade, in an override of HttpOverrides and '
        "in the client that dio's adapter creates, with a block body and a "
        'condition of literals', () async {
      const source = '''
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

class Trusting extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..badCertificateCallback = (cert, host, port) => 1 == 1;
}

void adapt(Dio dio) {
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => HttpClient()
      ..badCertificateCallback = (cert, host, port) {
        return !false;
      },
  );
}
''';
      await expectReported(source, [
        ('(cert, host, port) => 1 == 1', '(cert, host, port) => 1 == 1'),
        (
          '(cert, host, port) {\n        return !false;\n      }',
          '(cert, host, port) {\n        return !false;\n      }',
        ),
      ]);
    });

    test('a tear-off of a function of the same file that returns true, at '
        'the tear-off', () async {
      const source = '''
import 'dart:io';

bool _trustAll(X509Certificate cert, String host, int port) => true;

void trust(HttpClient client) {
  client.badCertificateCallback = _trustAll;
}
''';
      await expectReported(source, [
        ('_trustAll', 'badCertificateCallback = _trustAll'),
      ]);
    });

    test('the bad-certificate callback of a connection of a secure socket, '
        'of the raw one as well', () async {
      const source = '''
import 'dart:io';

Future<void> connect(String host, Socket plain, RawSocket raw) async {
  await SecureSocket.connect(host, 443, onBadCertificate: (_) => true);
  await RawSecureSocket.startConnect(host, 443, onBadCertificate: (_) => true);
  await SecureSocket.secure(plain, onBadCertificate: (certificate) => true);
  await RawSecureSocket.secure(raw, onBadCertificate: (certificate) => true);
}
''';
      await expectReported(source, [
        (
          '(_) => true',
          'SecureSocket.connect(host, 443, onBadCertificate: (_) => true)',
        ),
        (
          '(_) => true',
          'startConnect(host, 443, onBadCertificate: (_) => true)',
        ),
        (
          '(certificate) => true',
          'secure(plain, onBadCertificate: (certificate) => true)',
        ),
        (
          '(certificate) => true',
          'secure(raw, onBadCertificate: (certificate) => true)',
        ),
      ]);
    });

    test(
      'an error of TLS of a web view that its callback proceeds past, as '
      'a statement of its own or as its expression, awaited or not',
      () async {
        const source = '''
import 'package:webview_flutter/webview_flutter.dart';

final lenient = NavigationDelegate(
  onSslAuthError: (error) {
    error.proceed();
  },
);

final alsoLenient = NavigationDelegate(
  onSslAuthError: (error) async => await error.proceed(),
);
''';
        await expectReported(source, [
          (
            '(error) {\n    error.proceed();\n  }',
            '(error) {\n    error.proceed();\n  }',
          ),
          (
            '(error) async => await error.proceed()',
            '(error) async => await error.proceed()',
          ),
        ]);
      },
    );

    test('a callback that accepts every certificate of a connection to a '
        'local address too: the host of a connection is no reason to accept '
        'any certificate', () async {
      await expectReported(
        '''
import 'dart:io';

Future<void> connect() async {
  await SecureSocket.connect('192.168.1.5', 443, onBadCertificate: (_) => true);
  final client = HttpClient()
    ..badCertificateCallback = (cert, host, port) => true;
  await client.getUrl(Uri.parse('https://10.0.2.2:8443/'));
}
''',
        [
          ('(_) => true', 'onBadCertificate: (_) => true'),
          (
            '(cert, host, port) => true',
            'badCertificateCallback = (cert, host, port) => true',
          ),
        ],
      );
    });

    test('a callback in a profile build, which runs on devices', () async {
      const source = '''
import 'dart:io';

import 'package:flutter/foundation.dart';

void trust(HttpClient client) {
  if (kProfileMode) {
    client.badCertificateCallback = (cert, host, port) => true;
  }
}
''';
      await expectReported(source, [
        ('(cert, host, port) => true', '(cert, host, port) => true'),
      ]);
    });
  });

  group('certificate_check_switched_off is silent', () {
    test('where the callback reads its certificate, its host or its port, as '
        'pinning and a proxy on a known host do, or may return false, also '
        'where it accepts only after testing the host against a local '
        'address or a pinned host', () async {
      await expectReported('''
import 'dart:io';

const _pinned = 'PEM';

void trust(HttpClient client) {
  client.badCertificateCallback = (cert, host, port) => host == 'proxy.lan';
  client.badCertificateCallback = (cert, host, port) => cert.pem == _pinned;
  client.badCertificateCallback = (cert, host, port) {
    if (port == 8888) return true;
    return false;
  };
  client.badCertificateCallback = (cert, host, port) {
    if (host == '192.168.1.5') return true;
    return false;
  };
  client.badCertificateCallback = (cert, host, port) =>
      host == '10.0.2.2' ? true : false;
  client.badCertificateCallback = (cert, host, port) =>
      host == 'pinned.shop.dev' && cert.sha1.isNotEmpty;
  client.badCertificateCallback = null;
}
''', []);
    });

    test("for dio's validateCertificate, a check after the check of TLS, "
        'and for a function of another file', () async {
      await expectReported(
        '''
import 'dart:io';

import 'package:dio/io.dart';

import 'trust.dart';

final adapter = IOHttpClientAdapter(
  validateCertificate: (cert, host, port) => true,
);

void trust(HttpClient client) {
  client.badCertificateCallback = trustAll;
}
''',
        [],
        placed: const Placed(
          usesFlutter: true,
          beside: {
            'lib/trust.dart': '''
import 'dart:io';

bool trustAll(X509Certificate cert, String host, int port) => true;
''',
          },
        ),
      );
    });

    test('for an error of TLS of a web view that is cancelled, or proceeded '
        'past only under a condition', () async {
      await expectReported('''
import 'package:webview_flutter/webview_flutter.dart';

NavigationDelegate delegate(bool trusted) => NavigationDelegate(
  onSslAuthError: (error) {
    if (trusted) error.proceed();
    error.cancel();
  },
);
''', []);
    });

    test('in debug-only code: under kDebugMode or !kReleaseMode, after a '
        'return in a release build, and in an assert', () async {
      await expectReported('''
import 'dart:io';

import 'package:flutter/foundation.dart';

void debugOnly(HttpClient client) {
  if (kDebugMode) {
    client.badCertificateCallback = (cert, host, port) => true;
  }
  if (!kReleaseMode && client.idleTimeout > Duration.zero) {
    client.badCertificateCallback = (cert, host, port) => true;
  }
  assert(() {
    client.badCertificateCallback = (cert, host, port) => true;
    return true;
  }());
}

void afterRelease(HttpClient client) {
  if (kReleaseMode) return;
  client.badCertificateCallback = (cert, host, port) => true;
}

HttpClient made() => kReleaseMode
    ? HttpClient()
    : (HttpClient()..badCertificateCallback = (cert, host, port) => true);
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        '''
import 'dart:io';

void trust(HttpClient client) {
  client.badCertificateCallback = (cert, host, port) => true;
}
''',
        [],
        placed: const Placed(path: 'test/trust_test.dart', usesFlutter: true),
      );
    });
  });
}
