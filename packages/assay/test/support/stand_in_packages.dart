/// The stand-in packages, for the tests of the analyzer host: what a test
/// resolves in place of a package that cannot be among the packages of
/// assay itself, such as Flutter.
///
/// They are the ones assay's own rule-test harness resolves against, read
/// from where that harness keeps them, so that both hosts resolve one source
/// against the same declarations. The rule-testing package of the analyzer
/// brings a Flutter package of its own; it has no text controller, no focus
/// node, no scroll controller and no change notifier, and its animation
/// controller cannot be created or released, so the tests do not use it.
library;

import 'dart:io';

import 'package:analyzer/file_system/file_system.dart' show Folder;
import 'package:analyzer/file_system/file_system.dart' as resources show File;
import 'package:path/path.dart' as p;

import 'workspace.dart';

/// The files of every stand-in package: for the name of each package, the
/// text of each of its files by the path relative to the root of the
/// package, with forward slashes.
final Map<String, Map<String, String>> standInPackages = {
  for (final package in _packageDirectories())
    p.basename(package.path): {
      for (final file in _filesBelow(package))
        p.posix.joinAll(p.split(p.relative(file.path, from: package.path))):
            file.readAsStringSync(),
    },
};

List<Directory> _packageDirectories() =>
    Directory(
        p.join(
          workspacePackages()['assay_cli'] ?? '',
          'test',
          'fixtures',
          'stand_in_packages',
        ),
      ).listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));

List<File> _filesBelow(Directory directory) =>
    directory.listSync(recursive: true).whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));

/// Adds to the `dart:async` of the mock SDK below [sdkRoot] what code that
/// owns resources uses and the mock SDK leaves out: the periodic timer, the
/// members by which a timer is cancelled and asked whether it still runs,
/// and the stream controller.
///
/// The mock SDK is source in the file system of the test, and nothing has
/// read it before the first file is resolved.
///
/// Throws a [StateError] when the mock SDK does not declare its timer the
/// way this function knows it, which a new version of the rule-testing
/// package can bring about.
void addResourceTypesToMockSdk(Folder sdkRoot) {
  final library = sdkRoot
      .getFolder('lib')
      .getFolder('async')
      .getFile('async.dart');
  final source = library.readAsStringSync();
  if (!source.contains(_timerHead) || source.contains(_streamControllerName)) {
    throw StateError(
      'The dart:async of the mock SDK is not the one the members of a '
      'timer and the stream controller are added to.',
    );
  }
  library.writeAsStringSync(
    '${source.replaceFirst(_timerHead, '$_timerHead\n$_timerMembers')}\n'
    '$_streamController',
  );
}

const _timerHead = 'abstract interface class Timer {';

const _timerMembers = '''
  external factory Timer.periodic(
    Duration duration,
    void Function(Timer timer) callback,
  );

  void cancel();

  bool get isActive;
''';

const _streamControllerName = 'StreamController';

const _streamController =
    '''
abstract interface class $_streamControllerName<T> implements StreamSink<T> {
  external factory $_streamControllerName({
    void Function()? onListen,
    void Function()? onCancel,
    bool sync = false,
  });

  external factory $_streamControllerName.broadcast({
    void Function()? onListen,
    void Function()? onCancel,
    bool sync = false,
  });

  Stream<T> get stream;

  StreamSink<T> get sink;

  bool get isClosed;

  void add(T event);

  Future<void> close();
}
''';

/// Adds to the mock SDK below [sdkRoot] what code that talks to the network
/// uses and the mock SDK leaves out: to `dart:io` the client of HTTP with
/// its requests, responses and headers, the certificate of the peer and the
/// security context, the secure sockets, the web socket and the overrides
/// of HTTP; to `dart:core` the parsing of a URI, its constructors of HTTP
/// and HTTPS, and its parts.
///
/// Each is declared as the SDK declares it, as far as code that sends a
/// request, loads a page or checks a certificate reaches: a callback for a
/// certificate is taken where the SDK takes one, and the client's
/// `badCertificateCallback` is a setter alone.
///
/// Throws a [StateError] when the mock SDK does not declare its socket and
/// its URI the way this function knows them, or already declares what it
/// adds, which a new version of the rule-testing package can bring about.
void addNetworkTypesToMockSdk(Folder sdkRoot) {
  _editMockLibrary(
    _mockLibrary(sdkRoot, 'io/io.dart'),
    (source) => '$source\n$_ioNetworkTypes',
    known: _socketHead,
    added: 'class HttpClient ',
  );
  _editMockLibrary(
    _mockLibrary(sdkRoot, 'core/core.dart'),
    (source) => source.replaceFirst(_uriHead, '$_uriHead\n$_uriMembers'),
    known: _uriHead,
    added: 'static Uri parse(',
  );
}

/// Adds to the mock SDK below [sdkRoot] what code that hashes, encrypts
/// and draws random values uses and the mock SDK leaves out: to `dart:math`
/// the secure random generator; to `dart:convert` the members of a
/// converter, the sink of bytes, and the UTF-8 codec with `utf8`; to
/// `dart:typed_data` a list of bytes that is a list of integers and is made
/// from one.
///
/// Throws a [StateError] when the mock SDK does not declare its random
/// generator, its converter and its list of bytes the way this function
/// knows them, or already declares what it adds.
void addCryptographyTypesToMockSdk(Folder sdkRoot) {
  _editMockLibrary(
    _mockLibrary(sdkRoot, 'math/math.dart'),
    (source) => source.replaceFirst(_randomHead, '$_randomHead\n\n$_secure'),
    known: _randomHead,
    added: 'Random.secure',
  );
  _editMockLibrary(
    _mockLibrary(sdkRoot, 'convert/convert.dart'),
    (source) => source
        .replaceFirst(_asyncImport, "$_asyncImport\nimport 'dart:typed_data';")
        .replaceFirst(_converter, _converterWithMembers),
    known: _converter,
    added: 'Utf8Codec',
  );
  _editMockLibrary(
    _mockLibrary(sdkRoot, 'typed_data/typed_data.dart'),
    (source) => source.replaceFirst(_bytes, _bytesAsList),
    known: _bytes,
    added: 'Uint8List.fromList',
  );
}

/// Edits [library], a library of the mock SDK, by [edit]: the mock SDK is
/// source in the file system of the test, and nothing has read it before
/// the first file is resolved.
///
/// Throws a [StateError] when the library does not hold [known], the text
/// [edit] builds on, or holds [added] already.
void _editMockLibrary(
  resources.File library,
  String Function(String source) edit, {
  required String known,
  required String added,
}) {
  final source = library.readAsStringSync();
  if (!source.contains(known) || source.contains(added)) {
    throw StateError(
      'The ${library.shortName} of the mock SDK is not the one that '
      '`$added` is added to.',
    );
  }
  library.writeAsStringSync(edit(source));
}

/// The library of the mock SDK below [sdkRoot] at [path], relative to its
/// `lib` directory, with forward slashes.
resources.File _mockLibrary(Folder sdkRoot, String path) {
  var folder = sdkRoot.getFolder('lib');
  final [...directories, name] = path.split('/');
  for (final directory in directories) {
    folder = folder.getFolder(directory);
  }
  return folder.getFile(name);
}

const _socketHead =
    'abstract interface class Socket implements Stream<Uint8List>, IOSink {';

const _ioNetworkTypes = '''
abstract interface class X509Certificate {
  Uint8List get der;

  String get pem;

  Uint8List get sha1;

  String get subject;

  String get issuer;

  DateTime get startValidity;

  DateTime get endValidity;
}

abstract interface class SecurityContext {
  factory SecurityContext({bool withTrustedRoots = false}) => throw 0;

  static SecurityContext get defaultContext => throw 0;

  void setTrustedCertificates(String file, {String? password});

  void setTrustedCertificatesBytes(List<int> certBytes, {String? password});
}

abstract interface class HttpHeaders {
  String? value(String name);

  void add(String name, Object value, {bool preserveHeaderCase = false});

  void set(String name, Object value, {bool preserveHeaderCase = false});
}

abstract interface class HttpClientResponse implements Stream<List<int>> {
  int get statusCode;

  HttpHeaders get headers;

  X509Certificate? get certificate;
}

abstract interface class HttpClientRequest implements IOSink {
  HttpHeaders get headers;

  Uri get uri;

  Future<HttpClientResponse> close();
}

abstract interface class HttpClient {
  factory HttpClient({SecurityContext? context}) => throw 0;

  Duration idleTimeout = const Duration(seconds: 15);

  Duration? connectionTimeout;

  String? userAgent;

  void set badCertificateCallback(
    bool Function(X509Certificate cert, String host, int port)? callback,
  );

  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  );

  Future<HttpClientRequest> openUrl(String method, Uri url);

  Future<HttpClientRequest> get(String host, int port, String path);

  Future<HttpClientRequest> getUrl(Uri url);

  Future<HttpClientRequest> post(String host, int port, String path);

  Future<HttpClientRequest> postUrl(Uri url);

  Future<HttpClientRequest> put(String host, int port, String path);

  Future<HttpClientRequest> putUrl(Uri url);

  Future<HttpClientRequest> delete(String host, int port, String path);

  Future<HttpClientRequest> deleteUrl(Uri url);

  Future<HttpClientRequest> patch(String host, int port, String path);

  Future<HttpClientRequest> patchUrl(Uri url);

  Future<HttpClientRequest> head(String host, int port, String path);

  Future<HttpClientRequest> headUrl(Uri url);

  void close({bool force = false});
}

abstract class HttpOverrides {
  static HttpOverrides? get current => throw 0;

  static set global(HttpOverrides? overrides) {}

  static R runZoned<R>(
    R body(), {
    HttpClient Function(SecurityContext? context)? createHttpClient,
  }) => throw 0;

  static R runWithHttpOverrides<R>(R body(), HttpOverrides overrides) =>
      throw 0;

  HttpClient createHttpClient(SecurityContext? context) => throw 0;

  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) =>
      throw 0;
}

final class ConnectionTask<S> {
  Future<S> get socket => throw 0;

  void cancel() {}
}

abstract interface class SecureSocket implements Socket {
  static Future<SecureSocket> connect(
    host,
    int port, {
    SecurityContext? context,
    bool onBadCertificate(X509Certificate certificate)?,
    void keyLog(String line)?,
    List<String>? supportedProtocols,
    Duration? timeout,
  }) => throw 0;

  static Future<ConnectionTask<SecureSocket>> startConnect(
    host,
    int port, {
    SecurityContext? context,
    bool onBadCertificate(X509Certificate certificate)?,
    void keyLog(String line)?,
    List<String>? supportedProtocols,
  }) => throw 0;

  static Future<SecureSocket> secure(
    Socket socket, {
    host,
    SecurityContext? context,
    bool onBadCertificate(X509Certificate certificate)?,
    void keyLog(String line)?,
    List<String>? supportedProtocols,
  }) => throw 0;

  X509Certificate? get peerCertificate;
}

abstract interface class RawSocket {
  Future<RawSocket> close();
}

abstract interface class RawSecureSocket implements RawSocket {
  static Future<RawSecureSocket> connect(
    host,
    int port, {
    SecurityContext? context,
    bool onBadCertificate(X509Certificate certificate)?,
    void keyLog(String line)?,
    List<String>? supportedProtocols,
    Duration? timeout,
  }) => throw 0;

  static Future<ConnectionTask<RawSecureSocket>> startConnect(
    host,
    int port, {
    SecurityContext? context,
    bool onBadCertificate(X509Certificate certificate)?,
    void keyLog(String line)?,
    List<String>? supportedProtocols,
  }) => throw 0;

  static Future<RawSecureSocket> secure(
    RawSocket socket, {
    host,
    SecurityContext? context,
    bool onBadCertificate(X509Certificate certificate)?,
    void keyLog(String line)?,
    List<String>? supportedProtocols,
  }) => throw 0;

  X509Certificate? get peerCertificate;

  Future<RawSecureSocket> close();
}

abstract class WebSocket implements Stream<dynamic>, StreamSink<dynamic> {
  static Future<WebSocket> connect(
    String url, {
    Iterable<String>? protocols,
    Map<String, dynamic>? headers,
    HttpClient? customClient,
  }) => throw 0;

  void add(dynamic data);

  Future<dynamic> close([int? code, String? reason]);
}
''';

const _uriHead = 'abstract interface class Uri {';

const _uriMembers = '''
  static Uri parse(String uri, [int start = 0, int? end]) => throw 0;

  static Uri? tryParse(String uri, [int start = 0, int? end]) => throw 0;

  factory Uri.http(
    String authority, [
    String unencodedPath = '',
    Map<String, dynamic>? queryParameters,
  ]) => throw 0;

  factory Uri.https(
    String authority, [
    String unencodedPath = '',
    Map<String, dynamic>? queryParameters,
  ]) => throw 0;

  String get scheme;

  String get userInfo;

  String get host;

  int get port;

  String get path;

  String get query;

  String get fragment;

  List<String> get pathSegments;

  Map<String, String> get queryParameters;

  bool get hasScheme;

  bool get isAbsolute;

  bool isScheme(String scheme);

  Uri resolve(String reference);

  Uri replace({
    String? scheme,
    String? userInfo,
    String? host,
    int? port,
    String? path,
    Map<String, dynamic>? queryParameters,
  });
''';

const _randomHead = '  external factory Random([int? seed]);';

const _secure = '  external factory Random.secure();';

const _asyncImport = "import 'dart:async';";

const _converter =
    'abstract mixin class Converter<S, T> '
    'implements StreamTransformerBase<S, T> {}';

const _converterWithMembers = '''
abstract mixin class Converter<S, T> implements StreamTransformerBase<S, T> {
  const Converter();

  T convert(S input) => throw 0;

  Sink<S> startChunkedConversion(Sink<T> sink) => throw 0;

  Stream<T> bind(Stream<S> stream) => throw 0;
}

abstract class ByteConversionSink implements Sink<List<int>> {
  const ByteConversionSink();

  void add(List<int> chunk);

  void addSlice(List<int> chunk, int start, int end, bool isLast);
}

final class Utf8Codec implements Encoding {
  const Utf8Codec({bool allowMalformed = false});

  Uint8List encode(String input) => throw 0;

  String decode(List<int> codeUnits, {bool? allowMalformed}) => throw 0;
}

const Utf8Codec utf8 = Utf8Codec();''';

const _bytes = '''
abstract final class Uint8List {
  external factory Uint8List(int length);
}''';

const _bytesAsList = '''
abstract final class Uint8List implements List<int> {
  external factory Uint8List(int length);

  external factory Uint8List.fromList(List<int> elements);
}''';
