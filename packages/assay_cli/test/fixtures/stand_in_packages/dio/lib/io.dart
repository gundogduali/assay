/// A stand-in for the io library of dio, the adapter of dart:io:
/// declarations only.
library;

import 'dart:io';

import 'dio.dart';

typedef CreateHttpClient = HttpClient Function();

typedef OnHttpClientCreate = HttpClient? Function(HttpClient client);

typedef ValidateCertificate =
    bool Function(X509Certificate? certificate, String host, int port);

class IOHttpClientAdapter implements HttpClientAdapter {
  IOHttpClientAdapter({
    @Deprecated('Use createHttpClient instead.') this.onHttpClientCreate,
    this.createHttpClient,
    this.validateCertificate,
  });

  @Deprecated('Use createHttpClient instead.')
  OnHttpClientCreate? onHttpClientCreate;

  CreateHttpClient? createHttpClient;

  ValidateCertificate? validateCertificate;

  @override
  external void close({bool force = false});
}
