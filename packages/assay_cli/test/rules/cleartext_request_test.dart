import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = CleartextRequest();

  /// The project of every test uses the stand-in packages: http, dio,
  /// webview_flutter, url_launcher and Flutter.
  const withPackages = Placed(usesFlutter: true);

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of a text not reported before it, or a text and the
  /// text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<Object> texts, {
    Placed placed = withPackages,
    Map<String, Object?> parameters = const {},
  }) async {
    final seen = <String, int>{};
    ViolationRange placeOf(Object text) => switch (text) {
      (final String text, final String inside) => rangeOfText(
        source,
        text,
        inside: inside,
      ),
      final String text => rangeOfText(
        source,
        text,
        occurrence: seen.update(text, (n) => n + 1, ifAbsent: () => 0),
      ),
      _ => throw ArgumentError.value(text, 'text'),
    };
    expect(
      await violationsOf(rule, source, placed: placed, parameters: parameters),
      [for (final text in texts) isViolationOf(rule.name, placeOf(text))],
    );
  }

  group('cleartext_request declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix, with the rule parameter allowed_hosts, '
        'which names no host by default, and of the security class of '
        'transmission in clear text', () {
      expect(rule.name, 'cleartext_request');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, [CleartextRequest.allowedHosts]);
      expect(CleartextRequest.allowedHosts.name, 'allowed_hosts');
      expect(CleartextRequest.allowedHosts.defaultValue, isEmpty);
      expect(rule.security, const SecurityClass([319], MobileRisk.m5, 7.4));
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('cleartext_request reports', () {
    test('a URL of http given to a function of package:http, at the URL, '
        'with a message and a how-to-fix text that name its host', () async {
      const source = '''
import 'package:http/http.dart' as http;

Future<void> load() async {
  await http.get(Uri.parse('http://API.Shop.dev/items'));
}
''';
      final violations = await violationsOf(rule, source, placed: withPackages);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(source, "Uri.parse('http://API.Shop.dev/items')"),
        ),
      ]);
      expect(
        violations.single.message,
        'This request goes to api.shop.dev over plain HTTP, so anyone on the '
        'network can read and change it.',
      );
      expect(
        violations.single.howToFix,
        'Use https://; if api.shop.dev is a device on your local network, add '
        'it to allowed_hosts.',
      );
    });

    test('the URLs of the functions, the clients and the requests of '
        'package:http', () async {
      await expectReported(
        '''
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

Future<void> send(http.Client client) async {
  await http.post(Uri.parse('http://api.shop.dev/a'));
  await http.readBytes(Uri.parse('http://api.shop.dev/b'));
  await client.put(Uri.parse('http://api.shop.dev/c'));
  await IOClient().delete(Uri.parse('http://api.shop.dev/d'));
  await client.send(http.Request('GET', Uri.parse('http://api.shop.dev/e')));
  http.MultipartRequest('POST', Uri.parse('http://api.shop.dev/f'));
}
''',
        [
          "Uri.parse('http://api.shop.dev/a')",
          "Uri.parse('http://api.shop.dev/b')",
          "Uri.parse('http://api.shop.dev/c')",
          "Uri.parse('http://api.shop.dev/d')",
          "Uri.parse('http://api.shop.dev/e')",
          "Uri.parse('http://api.shop.dev/f')",
        ],
      );
    });

    test('the URLs and the hosts of the HttpClient of dart:io, made in every '
        'way, and the URL of a web socket, with the message of one', () async {
      const source = '''
import 'dart:io';

Future<void> send(HttpClient client) async {
  await client.getUrl(Uri.http('api.shop.dev:8080', '/a'));
  await client.openUrl('GET', Uri(scheme: 'http', host: 'api.shop.dev'));
  await client.get('api.shop.dev', 80, '/c');
  await client.open('GET', 'api.shop.dev', 80, '/d');
  await WebSocket.connect('ws://chat.shop.dev/socket');
}
''';
      await expectReported(source, [
        "Uri.http('api.shop.dev:8080', '/a')",
        "Uri(scheme: 'http', host: 'api.shop.dev')",
        ("'api.shop.dev'", "get('api.shop.dev'"),
        ("'api.shop.dev'", "open('GET', 'api.shop.dev'"),
        "'ws://chat.shop.dev/socket'",
      ]);
      final violations = await violationsOf(rule, source, placed: withPackages);
      expect(
        violations.last.message,
        'This connection goes to chat.shop.dev over a web socket without TLS, '
        'so anyone on the network can read and change it.',
      );
      expect(violations.last.howToFix, startsWith('Use wss://; '));
    });

    test(
      'the URLs of dio, by an absolute path, a Uri and its base URL',
      () async {
        await expectReported(
          '''
import 'package:dio/dio.dart';

Future<void> send(Dio dio) async {
  await dio.get<Object>('http://api.shop.dev/a');
  await dio.postUri<Object>(Uri.parse('http://api.shop.dev/b'));
  final configured = Dio(BaseOptions(baseUrl: 'http://api.shop.dev'));
  dio.options.baseUrl = 'http://api.shop.dev';
  configured.close();
}
''',
          [
            "'http://api.shop.dev/a'",
            "Uri.parse('http://api.shop.dev/b')",
            "'http://api.shop.dev'",
            "'http://api.shop.dev'",
          ],
        );
      },
    );

    test('the pages of a web view, the images of Flutter and a page that '
        'url_launcher opens in a web view of the app', () async {
      await expectReported(
        '''
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:webview_flutter/webview_flutter.dart';

Future<void> open(WebViewController controller) async {
  await controller.loadRequest(Uri.parse('http://shop.dev/a'));
  Image.network('http://cdn.shop.dev/b.png');
  const NetworkImage('http://cdn.shop.dev/c.png');
  await launchUrl(Uri.parse('http://shop.dev/d'), mode: LaunchMode.inAppWebView);
  await launchUrlString('http://shop.dev/e', mode: LaunchMode.inAppWebView);
}
''',
        [
          "Uri.parse('http://shop.dev/a')",
          "'http://cdn.shop.dev/b.png'",
          "'http://cdn.shop.dev/c.png'",
          "Uri.parse('http://shop.dev/d')",
          "'http://shop.dev/e'",
        ],
      );
    });

    test('a URL made of a constant, of another file as well, or of a local '
        'variable that keeps its value, interpolated or joined', () async {
      await expectReported(
        r'''
import 'package:http/http.dart' as http;

import 'config.dart';

class Api {
  static const base = 'http://api.shop.dev';
}

Future<void> send(String id) async {
  await http.get(Uri.parse('${Api.base}/items/$id'));
  await http.get(Uri.parse(Api.base + '/a'));
  await http.get(Uri.parse('$remote/b'));
  final url = 'http://api.shop.dev/c';
  await http.get(Uri.parse(url));
  var kept = 'http://api.shop.dev/d';
  await http.get(Uri.parse(kept));
  final address = Uri.parse('http://api.shop.dev/e');
  await http.get(address);
}
''',
        [
          r"Uri.parse('${Api.base}/items/$id')",
          "Uri.parse(Api.base + '/a')",
          r"Uri.parse('$remote/b')",
          'Uri.parse(url)',
          'Uri.parse(kept)',
          ('address', 'get(address)'),
        ],
        placed: const Placed(
          usesFlutter: true,
          beside: {
            'lib/config.dart': "const remote = 'http://remote.shop.dev';\n",
          },
        ),
      );
    });

    test('a constant or a local that keeps its value of a whole address at '
        'the start of an interpolation or of a +, whatever follows it, where '
        'its host is complete: a dotted name, a whole address or a host and '
        'a port', () async {
      await expectReported(
        r'''
import 'package:http/http.dart' as http;

const baseUrl = 'http://api.shop.com';
const withPort = 'http://api.shop.com:8080';
const byAddress = 'http://203.0.113.7';
const ofIpv6 = 'http://[2001:db8::1]';

class Api {
  static const host = 'http://api.shop.dev';
}

Future<void> calls(String endpoint) async {
  await http.get(Uri.parse('$baseUrl$endpoint'));
  await http.get(Uri.parse(baseUrl + endpoint));
  await http.get(Uri.parse('${Api.host}$endpoint'));
  await http.get(Uri.parse('$withPort$endpoint'));
  await http.get(Uri.parse(byAddress + endpoint));
  await http.get(Uri.parse('$ofIpv6$endpoint'));
  final kept = 'http://cdn.shop.dev';
  await http.get(Uri.parse(kept + endpoint));
}
''',
        [
          r"Uri.parse('$baseUrl$endpoint')",
          'Uri.parse(baseUrl + endpoint)',
          r"Uri.parse('${Api.host}$endpoint')",
          r"Uri.parse('$withPort$endpoint')",
          'Uri.parse(byAddress + endpoint)',
          r"Uri.parse('$ofIpv6$endpoint')",
          'Uri.parse(kept + endpoint)',
        ],
      );
    });

    test('a request in a profile build, which runs on devices', () async {
      await expectReported(
        '''
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

Future<void> send() async {
  if (kProfileMode) await http.get(Uri.parse('http://api.shop.dev'));
}
''',
        ["Uri.parse('http://api.shop.dev')"],
      );
    });
  });

  group('cleartext_request is silent', () {
    test('for https and wss, for a local host and for one that '
        'allowed_hosts names, itself or by a name above it, as a local host '
        'is compared: with or without a final dot, and an address of IPv6 '
        'with or without its brackets', () async {
      await expectReported(
        '''
import 'dart:io';

import 'package:http/http.dart' as http;

Future<void> send() async {
  await http.get(Uri.parse('https://api.shop.dev'));
  await WebSocket.connect('wss://chat.shop.dev');
  await http.get(Uri.parse('http://localhost:8080/a'));
  await http.get(Uri.parse('http://10.0.2.2:8080/a'));
  await http.get(Uri.parse('http://192.168.1.20/a'));
  await http.get(Uri.parse('http://[::1]:8080/a'));
  await http.get(Uri.parse('http://printer.local/a'));
  await http.get(Uri.parse('http://api.example.com/a'));
  await http.get(Uri.parse('http://printer.lan/a'));
  await http.get(Uri.parse('http://nas.corp.shop/a'));
  await http.get(Uri.parse('http://camera.lan./a'));
  await http.get(Uri.parse('http://[2001:db8::1]:8080/a'));
  await http.get(Uri.parse('http://[2001:db8::2]/a'));
}
''',
        [],
        parameters: {
          'allowed_hosts': [
            'Printer.lan',
            '*.corp.shop',
            'camera.lan',
            '2001:db8::1',
            '[2001:db8::2]',
          ],
        },
      );
    });

    test('for a host that the code does not write whole, and for a URL that '
        'goes to no request', () async {
      await expectReported(r'''
import 'package:http/http.dart' as http;

Future<void> send(String host, String domain, String path) async {
  await http.get(Uri.parse('http://$host/a'));
  await http.get(Uri.parse('http://api.$domain/a'));
  await http.get(Uri.http(host, '/a'));
  await http.get(Uri.parse(path));
  var moved = 'http://api.shop.dev';
  moved = path;
  await http.get(Uri.parse(moved));
  final link = 'http://api.shop.dev/help';
  print('See $link or http://api.shop.dev/terms');
}
''', []);
    });

    test('for a constant at the start of an address whose host what follows '
        'may run on: a scheme, a name of one label or ending at a dot, part '
        'of an address, a user before a password, and for a host written in '
        'the literal before what follows', () async {
      await expectReported(r'''
import 'package:http/http.dart' as http;

const scheme = 'http://';
const prefix = 'http://api.';
const device = 'http://printer';
const network = 'http://192.168.1';
const user = 'http://admin:';
const local = 'http://printer.local';

Future<void> calls(String rest) async {
  await http.get(Uri.parse('$scheme$rest'));
  await http.get(Uri.parse('$prefix$rest'));
  await http.get(Uri.parse(device + rest));
  await http.get(Uri.parse('$network$rest'));
  await http.get(Uri.parse('$user$rest@api.shop.com/'));
  await http.get(Uri.parse(local + rest));
  await http.get(Uri.parse('http://api.shop.com$rest'));
}
''', []);
    });

    test('for a relative path of dio and for url_launcher in the modes of a '
        'browser', () async {
      await expectReported('''
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> send(Dio dio) async {
  await dio.get<Object>('/users');
  await launchUrl(Uri.parse('http://shop.dev/a'));
  await launchUrl(
    Uri.parse('http://shop.dev/b'),
    mode: LaunchMode.externalApplication,
  );
}
''', []);
    });

    test(
      'in debug-only code, a constant chosen by the build mode among it',
      () async {
        await expectReported('''
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const base = kReleaseMode ? 'https://api.shop.dev' : 'http://dev.shop.dev';

Future<void> send() async {
  await http.get(Uri.parse(base));
  await http.get(
    Uri.parse(kDebugMode ? 'http://dev.shop.dev' : 'https://api.shop.dev'),
  );
  if (kDebugMode) await http.get(Uri.parse('http://dev.shop.dev'));
}
''', []);
      },
    );

    test('on the test side', () async {
      await expectReported(
        '''
import 'package:http/http.dart' as http;

Future<void> send() => http.get(Uri.parse('http://api.shop.dev'));
''',
        [],
        placed: const Placed(path: 'test/send_test.dart', usesFlutter: true),
      );
    });
  });
}
