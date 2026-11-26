/// A stand-in for the url_launcher_string library of url_launcher, which
/// opens an address given as a text: declarations only.
library;

import 'src/types.dart';

export 'src/types.dart';

external Future<bool> launchUrlString(
  String urlString, {
  LaunchMode mode = LaunchMode.platformDefault,
  WebViewConfiguration webViewConfiguration = const WebViewConfiguration(),
  BrowserConfiguration browserConfiguration = const BrowserConfiguration(),
  String? webOnlyWindowName,
});

external Future<bool> canLaunchUrlString(String urlString);
