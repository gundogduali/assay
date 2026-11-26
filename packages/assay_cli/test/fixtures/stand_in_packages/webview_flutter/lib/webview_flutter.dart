/// A stand-in for the webview_flutter library: declarations only.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

export 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart'
    show
        JavaScriptMessage,
        JavaScriptMode,
        LoadRequestMethod,
        NavigationDecision,
        NavigationRequest,
        WebResourceError;

class WebViewController {
  external WebViewController();

  external Future<void> loadFile(String absoluteFilePath);

  external Future<void> loadFlutterAsset(String key);

  external Future<void> loadHtmlString(String html, {String? baseUrl});

  external Future<void> loadRequest(
    Uri uri, {
    LoadRequestMethod method = LoadRequestMethod.get,
    Map<String, String> headers = const <String, String>{},
    Uint8List? body,
  });

  external Future<String?> currentUrl();

  external Future<void> reload();

  external Future<void> setNavigationDelegate(NavigationDelegate delegate);

  external Future<void> runJavaScript(String javaScript);

  external Future<Object> runJavaScriptReturningResult(String javaScript);

  external Future<void> addJavaScriptChannel(
    String name, {
    required void Function(JavaScriptMessage message) onMessageReceived,
  });

  external Future<void> removeJavaScriptChannel(String javaScriptChannelName);

  external Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode);

  external Future<void> setUserAgent(String? userAgent);
}

class NavigationDelegate {
  external NavigationDelegate({
    FutureOr<NavigationDecision> Function(NavigationRequest request)?
    onNavigationRequest,
    void Function(String url)? onPageStarted,
    void Function(String url)? onPageFinished,
    void Function(int progress)? onProgress,
    void Function(WebResourceError error)? onWebResourceError,
    void Function(SslAuthError request)? onSslAuthError,
  });
}

class SslAuthError {
  external String get description;

  external Future<void> proceed();

  external Future<void> cancel();
}

class WebViewWidget extends StatelessWidget {
  external WebViewWidget({Key? key, required WebViewController controller});

  @override
  external Widget build(BuildContext context);
}
