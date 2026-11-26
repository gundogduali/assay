import 'dart:io';

import 'package:encrypt/encrypt.dart';
import 'package:http/http.dart' as http;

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

/// The checks of security, for the application to name.
List<Object> get securityCode => [shopPassword, proxied, offers, sealed];
