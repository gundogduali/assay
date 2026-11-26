/// A stand-in for the io_client library of http: declarations only.
library;

import 'dart:io';

import 'http.dart';

class IOClient extends BaseClient {
  external IOClient([HttpClient? inner]);

  @override
  external Future<StreamedResponse> send(BaseRequest request);

  @override
  external void close();
}
