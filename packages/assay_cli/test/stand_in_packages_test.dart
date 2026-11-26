import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/memory_project.dart';
import 'support/stand_in_packages.dart';

/// A small widget with its state, which owns one resource of each kind and
/// releases each. The test of the stand-in packages in the analyzer host
/// resolves the same source.
const _widgetWithState = '''
import 'dart:async';

import 'package:flutter/material.dart';

class Search extends StatefulWidget {
  const Search({super.key, required this.changes});

  final Stream<String> changes;

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> with SingleTickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  final _events = StreamController<String>.broadcast();
  late final AnimationController _animation;
  late final StreamSubscription<String> _subscription;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _subscription = widget.changes.listen((text) {
      if (mounted) setState(() => _controller.text = text);
    });
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (timer) => _events.add('tick'),
    );
  }

  Future<void> _submit() async {
    await _animation.forward();
    if (!context.mounted) return;
    setState(_controller.clear);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _subscription.cancel();
    _animation.dispose();
    _events.close();
    _scrollController.dispose();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      controller: _scrollController,
      shrinkWrap: true,
      children: [
        TextField(controller: _controller, focusNode: _focusNode),
        GestureDetector(onTap: _submit, child: Text(_controller.text)),
      ],
    ),
  );
}
''';

/// For each stand-in package that code of security uses, and for the
/// network and cryptography of the SDK, a source that uses each of its
/// parts that assay's rules of security look at, by the name of the
/// package. The test of the stand-in packages in the other host resolves
/// the same sources.
const _usesOfSecurityPackages = {
  'dart:io': r'''
import 'dart:io';
import 'dart:math';

class TrustingProxy extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..badCertificateCallback = (certificate, host, port) =>
            certificate.pem.isNotEmpty && host == 'proxy.lan' && port == 8888;
}

Future<int> fetch(String host) async {
  HttpOverrides.global = TrustingProxy();
  final client = HttpClient(context: SecurityContext.defaultContext)
    ..idleTimeout = const Duration(seconds: 5);
  final request = await client.getUrl(Uri.parse('https://$host/'));
  request.headers.set('Accept', 'text/plain');
  final response = await request.close();
  final other = await client.open('GET', host, 443, '/');
  await other.close();
  final socket = await SecureSocket.connect(
    host,
    443,
    onBadCertificate: (certificate) => certificate.subject.contains(host),
  );
  socket.destroy();
  final raw = await RawSecureSocket.connect(host, 443);
  await raw.close();
  final webSocket = await WebSocket.connect('wss://$host/socket');
  await webSocket.close();
  client.close();
  return response.statusCode + Random.secure().nextInt(10);
}
''',
  'http': r'''
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

Future<String> fetch(Uri address) async {
  final response = await http.get(address, headers: {'Accept': 'text/plain'});
  final client = IOClient();
  try {
    final request = http.Request('POST', Uri.parse('https://example.com/a'))
      ..body = 'text';
    final streamed = await client.send(request);
    final read = await client.read(Uri.https('example.com', '/b'));
    final upload = http.MultipartRequest('POST', address)
      ..fields['name'] = read;
    await upload.send();
    return '${response.statusCode} ${streamed.statusCode} $read';
  } finally {
    client.close();
  }
}
''',
  'dio': '''
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

Dio client() {
  final dio = Dio(BaseOptions(baseUrl: 'https://example.com/'));
  dio.options.baseUrl = 'https://example.org/';
  dio.interceptors.add(LogInterceptor(responseBody: true));
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: HttpClient.new,
    validateCertificate: (certificate, host, port) =>
        certificate != null && host == 'example.org' && port == 443,
  );
  return dio;
}

Future<int> fetch(Dio dio, CancelToken cancelToken) async {
  final response = await dio.get<String>(
    '/items',
    cancelToken: cancelToken,
    options: Options(headers: {'Accept': 'text/plain'}),
  );
  final other = await dio.getUri<String>(Uri.parse('https://example.org/a'));
  return (response.statusCode ?? 0) + (other.statusCode ?? 0);
}
''',
  'webview_flutter': '''
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

class HelpPage extends StatelessWidget {
  HelpPage({super.key});

  final _controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) =>
            request.url.startsWith('https://example.com/')
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
        onSslAuthError: (error) => error.cancel(),
      ),
    )
    ..addJavaScriptChannel(
      'Bridge',
      onMessageReceived: (message) => debugPrint(message.message),
    )
    ..loadRequest(Uri.parse('https://example.com/help'));

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}
''',
  'url_launcher': '''
import 'package:url_launcher/url_launcher.dart';
import 'package:url_launcher/url_launcher_string.dart';

Future<bool> open(Uri address) async {
  if (!await canLaunchUrl(address)) return false;
  await launchUrl(address, mode: LaunchMode.externalApplication);
  return launchUrlString(
    'https://example.com/help',
    mode: LaunchMode.inAppWebView,
    webViewConfiguration: const WebViewConfiguration(enableJavaScript: false),
  );
}
''',
  'shared_preferences': '''
import 'package:shared_preferences/shared_preferences.dart';

Future<String?> remember(String theme) async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.setString('theme', theme);
  await preferences.setBool('onboarded', true);
  await SharedPreferencesAsync().setStringList('recent', [theme]);
  final cached = await SharedPreferencesWithCache.create(
    cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {'theme'}),
  );
  await cached.setString('theme', theme);
  return preferences.getString('theme') ?? cached.getString('theme');
}
''',
  'crypto': r'''
import 'dart:convert';

import 'package:crypto/crypto.dart';

String fingerprints(String text) {
  final bytes = utf8.encode(text);
  final digests = [md5, sha1, sha256, sha512].map((hash) => hash.convert(bytes));
  final signature = Hmac(sha256, utf8.encode('label')).convert(bytes);
  return '${digests.toList()} $signature';
}
''',
  'encrypt': r'''
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as encrypt;

String sealed(String text) {
  final key = encrypt.Key.fromSecureRandom(32);
  final iv = encrypt.IV.fromSecureRandom(16);
  final encrypter = encrypt.Encrypter(
    encrypt.AES(key, mode: encrypt.AESMode.gcm),
  );
  final encrypted = encrypter.encrypt(text, iv: iv);
  final zeros = encrypt.IV(Uint8List.fromList(List.filled(16, 0)));
  return '${iv.base64}:${encrypted.base64}:${zeros.bytes.length}';
}
''',
  'go_router': r'''
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

final router = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/item/:id',
      builder: (context, state) => Text(
        '${state.pathParameters['id']} '
        '${state.uri.queryParameters['tab']} ${state.extra}',
      ),
      redirect: (context, state) => state.uri.path.isEmpty ? '/' : null,
    ),
  ],
);

void openItem(BuildContext context, String id) =>
    context.go('/item/$id', extra: id);
''',
  'app_links': '''
import 'dart:async';

import 'package:app_links/app_links.dart';

Future<StreamSubscription<Uri>> follow(void Function(Uri link) open) async {
  final links = AppLinks();
  final initial = await links.getInitialLink();
  if (initial != null) open(initial);
  return links.uriLinkStream.listen(open);
}
''',
  'flutter': '''
import 'package:flutter/widgets.dart';

const modes = [kReleaseMode, kProfileMode, kDebugMode, kIsWeb];

Widget avatar(String address) => Column(
  children: [
    Image.network(address),
    Image(image: NetworkImage(address, scale: 2)),
  ],
);
''',
};

void main() {
  /// The diagnostics the analyzer has for the file at the absolute [path] of
  /// [project].
  Future<List<Diagnostic>> diagnosticsAt(Project project, String path) async =>
      (await project.resolve(path)).diagnostics;

  group('the stand-in packages', () {
    test('hold Flutter', () {
      expect(standInPackages.keys, contains('flutter'));
      expect(
        standInPackages['flutter']?.keys,
        containsAll(['lib/widgets.dart', 'lib/material.dart']),
      );
    });

    test('let a small widget with a State resolve without a diagnostic in a '
        'memory project that uses Flutter', () async {
      final project = memoryProject({
        'lib/search.dart': _widgetWithState,
      }, usesFlutter: true);
      addTearDown(project.dispose);

      expect(
        await diagnosticsAt(project, project.absolutePath('lib/search.dart')),
        isEmpty,
      );
    });

    test('resolve without a diagnostic themselves, each of their '
        'libraries', () async {
      final project = memoryProject(const {}, usesFlutter: true);
      addTearDown(project.dispose);

      for (final MapEntry(key: package, value: files)
          in standInPackages.entries) {
        // A stand-in package has a pubspec besides its libraries, by which
        // a fixture project on disk takes it by path.
        for (final file in files.keys.where((file) => file.endsWith('.dart'))) {
          final path = p.join(
            standInPackageRoot(package),
            p.joinAll(p.posix.split(file)),
          );

          expect(await diagnosticsAt(project, path), isEmpty, reason: path);
        }
      }
    });

    test('hold the packages that the rules of security judge, with the '
        'platform interface of webview_flutter beside it', () {
      expect(
        standInPackages.keys,
        containsAll([
          'app_links',
          'crypto',
          'dio',
          'encrypt',
          'go_router',
          'http',
          'shared_preferences',
          'url_launcher',
          'webview_flutter',
          'webview_flutter_platform_interface',
        ]),
      );
    });

    for (final MapEntry(key: uses, value: source)
        in _usesOfSecurityPackages.entries) {
      test('let a source that uses $uses resolve without a diagnostic in a '
          'memory project that uses Flutter', () async {
        final project = memoryProject({
          'lib/uses.dart': source,
        }, usesFlutter: true);
        addTearDown(project.dispose);

        expect(
          await diagnosticsAt(project, project.absolutePath('lib/uses.dart')),
          isEmpty,
        );
      });
    }

    test('are no files of the memory project that uses them', () {
      final project = memoryProject({
        'lib/search.dart': _widgetWithState,
      }, usesFlutter: true);
      addTearDown(project.dispose);

      expect(project.dartFiles().map(project.relativePath), [
        'lib/search.dart',
      ]);
    });

    test('are not among the packages of a memory project that does not use '
        'Flutter', () async {
      final project = memoryProject({'lib/search.dart': _widgetWithState});
      addTearDown(project.dispose);

      final diagnostics = await diagnosticsAt(
        project,
        project.absolutePath('lib/search.dart'),
      );

      expect(
        diagnostics.map(
          (diagnostic) => diagnostic.diagnosticCode.lowerCaseName,
        ),
        contains('uri_does_not_exist'),
      );
    });
  });
}
