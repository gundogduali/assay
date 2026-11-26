/// A stand-in for the url_launcher library: declarations only.
library;

import 'src/types.dart';

export 'src/types.dart';

external Future<bool> launchUrl(
  Uri url, {
  LaunchMode mode = LaunchMode.platformDefault,
  WebViewConfiguration webViewConfiguration = const WebViewConfiguration(),
  BrowserConfiguration browserConfiguration = const BrowserConfiguration(),
  String? webOnlyWindowName,
});

external Future<bool> canLaunchUrl(Uri url);

external Future<void> closeInAppWebView();

external Future<bool> supportsLaunchMode(LaunchMode mode);

@Deprecated('Use launchUrl instead.')
external Future<bool> launch(
  String urlString, {
  bool? forceSafariVC,
  bool forceWebView = false,
  bool enableJavaScript = false,
  bool enableDomStorage = false,
  bool universalLinksOnly = false,
  Map<String, String> headers = const <String, String>{},
  String? webOnlyWindowName,
});

@Deprecated('Use canLaunchUrl instead.')
external Future<bool> canLaunch(String urlString);
