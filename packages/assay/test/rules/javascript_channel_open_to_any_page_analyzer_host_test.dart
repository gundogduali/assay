import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `javascript_channel_open_to_any_page`: a part
/// of the places of its own-harness tests in the `assay_cli` package. The
/// project uses the stand-in packages, webview_flutter among them.
void main() {
  const rule = JavascriptChannelOpenToAnyPage();

  group('javascript_channel_open_to_any_page in the analyzer host', () {
    test('reports a channel of a controller that one cascade, or the calls '
        'on one local, set to run any JavaScript and to load a page', () async {
      const source = '''
import 'package:webview_flutter/webview_flutter.dart';

WebViewController shop(Uri page) => WebViewController()
  ..setJavaScriptMode(JavaScriptMode.unrestricted)
  ..addJavaScriptChannel('Cart', onMessageReceived: (message) {})
  ..loadRequest(page);

Future<void> show(Uri page) async {
  final controller = WebViewController();
  await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
  await controller.addJavaScriptChannel('Bridge', onMessageReceived: (_) {});
  await controller.loadRequest(page);
}
''';
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(
            source,
            "addJavaScriptChannel('Cart', onMessageReceived: (message) {})",
          ),
          rangeOfText(
            source,
            "addJavaScriptChannel('Bridge', onMessageReceived: (_) {})",
          ),
        ]),
      );
    });

    test('is silent where a navigation delegate decides which pages load '
        "and where the WebView loads only the app's own content", () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
import 'package:webview_flutter/webview_flutter.dart';

List<WebViewController> views(Uri page) => [
  WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) => NavigationDecision.prevent,
      ),
    )
    ..addJavaScriptChannel('Cart', onMessageReceived: (_) {})
    ..loadRequest(page),
  WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..addJavaScriptChannel('Cart', onMessageReceived: (_) {})
    ..loadFlutterAsset('assets/cart.html'),
];
''', []),
      );
    });
  });
}
