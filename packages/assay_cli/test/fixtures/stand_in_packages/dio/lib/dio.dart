/// A stand-in for the dio library: declarations only.
library;

typedef ProgressCallback = void Function(int count, int total);

abstract class Dio {
  external factory Dio([BaseOptions? options]);

  late BaseOptions options;

  Interceptors get interceptors;

  late HttpClientAdapter httpClientAdapter;

  void close({bool force = false});

  Future<Response<T>> head<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  });

  Future<Response<T>> headUri<T>(
    Uri uri, {
    Object? data,
    Options? options,
    CancelToken? cancelToken,
  });

  Future<Response<T>> get<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> getUri<T>(
    Uri uri, {
    Object? data,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> postUri<T>(
    Uri uri, {
    Object? data,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> put<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> putUri<T>(
    Uri uri, {
    Object? data,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> patch<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> patchUri<T>(
    Uri uri, {
    Object? data,
    Options? options,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> delete<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  });

  Future<Response<T>> deleteUri<T>(
    Uri uri, {
    Object? data,
    Options? options,
    CancelToken? cancelToken,
  });

  Future<Response<T>> request<T>(
    String url, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
    Options? options,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> requestUri<T>(
    Uri uri, {
    Object? data,
    CancelToken? cancelToken,
    Options? options,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  });

  Future<Response<T>> fetch<T>(RequestOptions requestOptions);
}

abstract class HttpClientAdapter {
  void close({bool force = false});
}

mixin OptionsMixin {
  external String get baseUrl;

  external set baseUrl(String value);

  external Map<String, dynamic> get queryParameters;

  external set queryParameters(Map<String, dynamic> value);
}

class BaseOptions with OptionsMixin {
  external BaseOptions({
    String? method,
    Duration? connectTimeout,
    Duration? receiveTimeout,
    Duration? sendTimeout,
    String baseUrl = '',
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? extra,
    Map<String, dynamic>? headers,
    String? contentType,
  });

  external Map<String, dynamic> get headers;

  external set headers(Map<String, dynamic>? headers);
}

class Options {
  Options({
    this.method,
    this.sendTimeout,
    this.receiveTimeout,
    this.extra,
    this.headers,
    this.contentType,
  });

  String? method;

  Duration? sendTimeout;

  Duration? receiveTimeout;

  Map<String, dynamic>? extra;

  Map<String, dynamic>? headers;

  String? contentType;
}

class RequestOptions with OptionsMixin {
  external RequestOptions({
    String path = '',
    Object? data,
    String? method,
    String? baseUrl,
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
    CancelToken? cancelToken,
  });

  external String get path;

  external set path(String value);

  external Object? get data;

  external Map<String, dynamic> get headers;

  external set headers(Map<String, dynamic>? headers);

  external Uri get uri;
}

class Response<T> {
  Response({
    this.data,
    required this.requestOptions,
    this.statusCode,
    this.statusMessage,
  });

  T? data;

  RequestOptions requestOptions;

  int? statusCode;

  String? statusMessage;
}

class DioException implements Exception {
  DioException({required this.requestOptions, this.response, this.message});

  final RequestOptions requestOptions;

  final Response<dynamic>? response;

  final String? message;
}

class CancelToken {
  CancelToken();

  external bool get isCancelled;

  external void cancel([Object? reason]);
}

class Interceptors {
  external int get length;

  external void add(Interceptor interceptor);

  external void addAll(Iterable<Interceptor> interceptors);

  external bool remove(Object? interceptor);

  external void clear();
}

class RequestInterceptorHandler {
  external void next(RequestOptions requestOptions);

  external void resolve(Response<dynamic> response);

  external void reject(DioException error);
}

class ResponseInterceptorHandler {
  external void next(Response<dynamic> response);

  external void reject(DioException error);
}

class ErrorInterceptorHandler {
  external void next(DioException error);

  external void resolve(Response<dynamic> response);
}

class Interceptor {
  const Interceptor();

  external void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  );

  external void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  );

  external void onError(DioException error, ErrorInterceptorHandler handler);
}

class LogInterceptor extends Interceptor {
  LogInterceptor({
    this.request = true,
    this.requestHeader = true,
    this.requestBody = false,
    this.responseHeader = true,
    this.responseBody = false,
    this.error = true,
    this.logPrint = _debugPrint,
  });

  bool request;

  bool requestHeader;

  bool requestBody;

  bool responseHeader;

  bool responseBody;

  bool error;

  void Function(Object object) logPrint;
}

external void _debugPrint(Object object);
