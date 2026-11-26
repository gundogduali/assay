/// A stand-in for the http library: declarations only.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

external Future<Response> head(Uri url, {Map<String, String>? headers});

external Future<Response> get(Uri url, {Map<String, String>? headers});

external Future<Response> post(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Encoding? encoding,
});

external Future<Response> put(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Encoding? encoding,
});

external Future<Response> patch(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Encoding? encoding,
});

external Future<Response> delete(
  Uri url, {
  Map<String, String>? headers,
  Object? body,
  Encoding? encoding,
});

external Future<String> read(Uri url, {Map<String, String>? headers});

external Future<Uint8List> readBytes(Uri url, {Map<String, String>? headers});

abstract interface class Client {
  external factory Client();

  Future<Response> head(Uri url, {Map<String, String>? headers});

  Future<Response> get(Uri url, {Map<String, String>? headers});

  Future<Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  });

  Future<Response> put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  });

  Future<Response> patch(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  });

  Future<Response> delete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  });

  Future<String> read(Uri url, {Map<String, String>? headers});

  Future<Uint8List> readBytes(Uri url, {Map<String, String>? headers});

  Future<StreamedResponse> send(BaseRequest request);

  void close();
}

abstract mixin class BaseClient implements Client {
  @override
  external Future<Response> head(Uri url, {Map<String, String>? headers});

  @override
  external Future<Response> get(Uri url, {Map<String, String>? headers});

  @override
  external Future<Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  });

  @override
  external Future<Response> put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  });

  @override
  external Future<Response> patch(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  });

  @override
  external Future<Response> delete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
  });

  @override
  external Future<String> read(Uri url, {Map<String, String>? headers});

  @override
  external Future<Uint8List> readBytes(Uri url, {Map<String, String>? headers});

  @override
  Future<StreamedResponse> send(BaseRequest request);

  @override
  external void close();
}

abstract class BaseRequest {
  BaseRequest(this.method, this.url);

  final String method;

  final Uri url;

  external Map<String, String> get headers;

  external Future<StreamedResponse> send();
}

class Request extends BaseRequest {
  Request(super.method, super.url);

  external String get body;

  external set body(String value);

  external Map<String, String> get bodyFields;

  external set bodyFields(Map<String, String> fields);
}

class StreamedRequest extends BaseRequest {
  StreamedRequest(super.method, super.url);

  external EventSink<List<int>> get sink;
}

class MultipartRequest extends BaseRequest {
  MultipartRequest(super.method, super.url);

  external Map<String, String> get fields;

  external List<MultipartFile> get files;
}

class MultipartFile {
  external factory MultipartFile.fromString(
    String field,
    String value, {
    String? filename,
  });

  external factory MultipartFile.fromBytes(
    String field,
    List<int> value, {
    String? filename,
  });

  external String get field;

  external String? get filename;
}

abstract class BaseResponse {
  BaseResponse(this.statusCode, {this.request, this.headers = const {}});

  final int statusCode;

  final BaseRequest? request;

  final Map<String, String> headers;
}

class Response extends BaseResponse {
  Response(this.body, super.statusCode, {super.request, super.headers});

  final String body;

  external Uint8List get bodyBytes;
}

class StreamedResponse extends BaseResponse {
  StreamedResponse(
    this.stream,
    super.statusCode, {
    super.request,
    super.headers,
  });

  final Stream<List<int>> stream;
}

class ClientException implements Exception {
  ClientException(this.message, [this.uri]);

  final String message;

  final Uri? uri;
}
