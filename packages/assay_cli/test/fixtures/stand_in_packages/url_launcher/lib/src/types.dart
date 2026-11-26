enum LaunchMode {
  platformDefault,
  inAppWebView,
  inAppBrowserView,
  externalApplication,
  externalNonBrowserApplication,
}

class WebViewConfiguration {
  const WebViewConfiguration({
    this.enableJavaScript = true,
    this.enableDomStorage = true,
    this.headers = const <String, String>{},
  });

  final bool enableJavaScript;

  final bool enableDomStorage;

  final Map<String, String> headers;
}

class BrowserConfiguration {
  const BrowserConfiguration({this.showTitle = false});

  final bool showTitle;
}
