import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `cleartext_request`: a part of the places of
/// its own-harness tests in the `assay_cli` package. The project uses the
/// stand-in packages, which give the mock SDK the client of HTTP and the
/// parts of a URI.
void main() {
  const rule = CleartextRequest();
  const withPackages = ResolvedAgainst(usesFlutter: true);

  group('cleartext_request in the analyzer host', () {
    test('reports a URL of http given to package:http, the HttpClient of '
        'dart:io, dio and a web view, made of a constant and of a final '
        'local as well, and of a constant of a whole address followed by '
        'anything', () async {
      const source = r'''
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';

class Api {
  static const base = 'http://api.shop.dev';
}

Future<void> send(HttpClient client, Dio dio, WebViewController view) async {
  await http.get(Uri.parse('${Api.base}/items'));
  await http.get(Uri.parse(Api.base + view.toString()));
  await client.getUrl(Uri.http('api.shop.dev', '/a'));
  final page = 'http://shop.dev/page';
  await view.loadRequest(Uri.parse(page));
  dio.options.baseUrl = 'http://api.shop.dev/v1';
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, r"Uri.parse('${Api.base}/items')"),
          rangeOfText(source, 'Uri.parse(Api.base + view.toString())'),
          rangeOfText(source, "Uri.http('api.shop.dev', '/a')"),
          rangeOfText(source, 'Uri.parse(page)'),
          rangeOfText(source, "'http://api.shop.dev/v1'"),
        ]),
        against: withPackages,
      );
    });

    test('is silent for https, a local host, a host that allowed_hosts '
        'names, a host not written whole and debug-only code', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(r'''
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

Future<void> send(String server) async {
  await http.get(Uri.parse('https://api.shop.dev'));
  await http.get(Uri.parse('http://10.0.2.2:8080/a'));
  await http.get(Uri.parse('http://printer.lan/a'));
  await http.get(Uri.parse('http://printer.lan./a'));
  await http.get(Uri.parse('http://$server/a'));
  if (kDebugMode) await http.get(Uri.parse('http://dev.shop.dev'));
}
''', []),
        parameters: const SetRuleParameters(
          values: {
            'allowed_hosts': ['printer.lan'],
          },
        ),
        against: withPackages,
      );
    });
  });
}
