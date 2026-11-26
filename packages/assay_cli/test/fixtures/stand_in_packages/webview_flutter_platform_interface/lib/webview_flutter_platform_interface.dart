/// A stand-in for the platform interface of webview_flutter, the library
/// in which webview_flutter's JavaScript mode, JavaScript message and
/// navigation request are declared: declarations only.
library;

enum JavaScriptMode { disabled, unrestricted }

class JavaScriptMessage {
  const JavaScriptMessage({required this.message});

  final String message;
}

enum LoadRequestMethod { get, post }

class NavigationRequest {
  const NavigationRequest({required this.url, required this.isMainFrame});

  final String url;

  final bool isMainFrame;
}

enum NavigationDecision { prevent, navigate }

class WebResourceError {
  const WebResourceError({required this.errorCode, required this.description});

  final int errorCode;

  final String description;
}
