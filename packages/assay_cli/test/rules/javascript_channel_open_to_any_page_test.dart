import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = JavascriptChannelOpenToAnyPage();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of a text not reported before it.
  Future<void> expectReported(
    String source,
    List<String> texts, {
    Placed placed = const Placed(),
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

  group('javascript_channel_open_to_any_page declares', () {
    test('that it is an advisory rule of Flutter whose lowest preset is '
        'recommended, without a fix and a rule parameter of its own, of the '
        'security class of a bridge open to any page', () {
      expect(rule.name, 'javascript_channel_open_to_any_page');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.flutter);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
      expect(rule.security, const SecurityClass([749], MobileRisk.m8, 6.1));
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('javascript_channel_open_to_any_page reports', () {
    test('a channel of a controller that one cascade sets to run any '
        'JavaScript and to load a page, from the name of the method on, '
        'with a message that names the channel', () async {
      const source = '''
import 'package:webview_flutter/webview_flutter.dart';

WebViewController shop(Uri page) => WebViewController()
  ..setJavaScriptMode(JavaScriptMode.unrestricted)
  ..addJavaScriptChannel('Cart', onMessageReceived: (message) {})
  ..loadRequest(page);
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(
            source,
            "addJavaScriptChannel('Cart', onMessageReceived: (message) {})",
          ),
        ),
      ]);
      expect(
        violations.single.message,
        "Any page this WebView opens can call the JavaScript channel 'Cart'.",
      );
    });

    test('a channel of a field given a cascade and loaded in the same '
        'function, of a local, and with a navigation delegate that decides '
        'nothing', () async {
      const source = '''
import 'package:webview_flutter/webview_flutter.dart';

class Shop {
  late final WebViewController _controller;

  void open(Uri page) {
    _controller = WebViewController()
      ..setJavaScriptMode(.unrestricted)
      ..addJavaScriptChannel('Bridge', onMessageReceived: _received);
    _controller.loadRequest(page);
  }

  void _received(JavaScriptMessage message) {}
}

Future<void> show(Uri page, String channel) async {
  final controller = WebViewController();
  await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
  await controller.setNavigationDelegate(
    NavigationDelegate(onPageFinished: (url) {}),
  );
  await controller.addJavaScriptChannel(channel, onMessageReceived: (_) {});
  await controller.loadRequest(page);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(
          rule.name,
          rangeOfText(
            source,
            "addJavaScriptChannel('Bridge', onMessageReceived: _received)",
          ),
        ),
        isViolationOf(
          rule.name,
          rangeOfText(
            source,
            'addJavaScriptChannel(channel, onMessageReceived: (_) {})',
          ),
        ),
      ]);
      expect(
        violations.last.message,
        'Any page this WebView opens can call this JavaScript channel.',
      );
    });
  });

  group('javascript_channel_open_to_any_page is silent', () {
    test('where the code sets a navigation delegate that decides which '
        'pages load, or one it does not make itself', () async {
      await expectReported('''
import 'package:webview_flutter/webview_flutter.dart';

WebViewController shop(Uri page, NavigationDelegate delegate) {
  WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(delegate)
    ..addJavaScriptChannel('Cart', onMessageReceived: (_) {})
    ..loadRequest(page);
  return WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) => request.url.startsWith('https://shop.dev/')
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ),
    )
    ..addJavaScriptChannel('Cart', onMessageReceived: (_) {})
    ..loadRequest(page);
}
''', []);
    });

    test("where the WebView loads only the app's own content, and where "
        'JavaScript is left as it starts or disabled', () async {
      await expectReported('''
import 'package:webview_flutter/webview_flutter.dart';

List<WebViewController> views(Uri page, String html) => [
  WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..addJavaScriptChannel('Cart', onMessageReceived: (_) {})
    ..loadFlutterAsset('assets/cart.html'),
  WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..addJavaScriptChannel('Cart', onMessageReceived: (_) {})
    ..loadHtmlString(html),
  WebViewController()
    ..addJavaScriptChannel('Cart', onMessageReceived: (_) {})
    ..loadRequest(page),
  WebViewController()
    ..setJavaScriptMode(JavaScriptMode.disabled)
    ..addJavaScriptChannel('Cart', onMessageReceived: (_) {})
    ..loadRequest(page),
];
''', []);
    });

    test('for a controller set up across the methods of a class', () async {
      await expectReported('''
import 'package:webview_flutter/webview_flutter.dart';

class Shop {
  final _controller = WebViewController();

  void setUp() {
    _controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('Cart', onMessageReceived: (_) {});
  }

  void open(Uri page) => _controller.loadRequest(page);
}
''', []);
    });

    test('in debug-only code', () async {
      await expectReported('''
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

void open(WebViewController controller, Uri page) {
  controller
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..loadRequest(page);
  if (kDebugMode) {
    controller.addJavaScriptChannel('Inspector', onMessageReceived: (_) {});
  }
}
''', []);
    });

    test('on the test side', () async {
      await expectReported(
        '''
import 'package:webview_flutter/webview_flutter.dart';

WebViewController shop(Uri page) => WebViewController()
  ..setJavaScriptMode(JavaScriptMode.unrestricted)
  ..addJavaScriptChannel('Cart', onMessageReceived: (message) {})
  ..loadRequest(page);
''',
        [],
        placed: const Placed(path: 'test/shop_test.dart'),
      );
    });
  });
}
