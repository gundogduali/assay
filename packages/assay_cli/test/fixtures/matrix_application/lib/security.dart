import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import 'web_bridge.dart';

/// The password the application signs in to the shop with.
const shopPassword = 'Shop2Signin';

/// A client of the shop's own proxy, which it trusts.
HttpClient proxied() =>
    HttpClient()..badCertificateCallback = (_, _, _) => true;

/// The offers of the shop today.
Future<http.Response> offers() =>
    http.get(Uri.parse('http://offers.shop.dev/today'));

/// [text] sealed with [key].
Encrypted sealed(Key key, String text) =>
    Encrypter(AES(key, mode: AESMode.ecb)).encrypt(text);

/// A new token of a session with the shop.
String newSessionToken() => '${Random().nextDouble()}';

/// [password] as the shop keeps it.
String storedPassword(String password) =>
    md5.convert(utf8.encode(password)).toString();

/// Writes to the log that the shop signed in with [token].
void signedIn(String token) => debugPrint('Signed in with $token');

/// The configuration of the shop's service, which the application ships.
const serviceConfiguration = 'assets/config/service.json';

/// The checks of security and the bridges to the web, for the application
/// to name.
List<Object> get securityCode => [
  serviceConfiguration,
  shopPassword,
  proxied,
  offers,
  sealed,
  newSessionToken,
  storedPassword,
  signedIn,
  ...webBridge,
];
