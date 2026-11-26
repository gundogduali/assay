import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// A web view of the cart at [page], which tells the application what the
/// cart holds.
Future<WebViewController> cartView(Uri page) async {
  final view = WebViewController();
  await view.setJavaScriptMode(JavaScriptMode.unrestricted);
  await view.addJavaScriptChannel('Cart', onMessageReceived: _received);
  await view.loadRequest(page);
  return view;
}

void _received(JavaScriptMessage message) => debugPrint(message.message);

/// A web view of the page that the link of [state] opened.
Future<WebViewController> linkedView(GoRouterState state) async {
  final view = WebViewController();
  await view.loadRequest(state.uri);
  return view;
}

/// Keeps [token], the token of the session with the shop.
Future<bool> keepSession(SharedPreferences preferences, String token) =>
    preferences.setString('session', token);

/// The bridges to the web, for the application to name.
List<Object> get webBridge => [cartView, linkedView, keepSession];
