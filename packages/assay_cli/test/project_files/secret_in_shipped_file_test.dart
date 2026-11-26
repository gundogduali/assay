/// `secret_in_shipped_file` on small projects on disk: the secrets it
/// finds in the pubspec and the declared assets, the keys public by design
/// and the files it leaves alone. Every credential of a provider's shape is
/// made at run time from its parts, so that no source holds one.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/temporary_project.dart';

void main() {
  group('secret_in_shipped_file', () {
    test('reports a secret-like value under a credential name in a declared '
        '.env file at the value, naming its kind and its name and never the '
        'value', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['.env']),
        '.env':
            '# The service.\nAPI_URL=https://api.shop.dev\n'
            'API_SECRET=$_secret\n',
      });

      expect(_placed(result), ['.env:3:12-3:30']);
      final violation = result.violations.single;
      expect(
        violation.message,
        "This is a secret bound to 'API_SECRET' in a file the app ships: "
        'whoever has the app has it.',
      );
      expect(violation.howToFix, SecretInShippedFile.howToFixInAsset);
      expect(violation.message, isNot(contains(_secret)));
      expect(violation.howToFix, isNot(contains(_secret)));
      expect(result.files.map((file) => file.path), ['.env', 'pubspec.yaml']);
    });

    test('finds a .env file in a declared directory, which Flutter ships '
        'although its name starts with a dot, and reads no .env file in a '
        'directory not declared', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/config/']),
        'assets/config/.env': 'export API_SECRET="$_secret"\n',
        'assets/env/.env': 'API_SECRET=$_secret\n',
      });

      expect(_placed(result), ['assets/config/.env:1:19-1:39']);
      expect(result.projectFiles?.filesRead, 2);
    });

    test('reads the lines of .properties and .ini files, those that end '
        'with CRLF as well', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/service.properties':
            '! The service\nsigning.password: '
            '$_secret\n',
        'assets/service.ini':
            '[service]\r\nhost = api.shop.dev\r\n'
            "token = '$_secret' ; the service's token\r\n",
      });

      expect(_placed(result), [
        'assets/service.ini:3:9-3:29',
        'assets/service.properties:2:19-2:37',
      ]);
    });

    test('says nothing of the labels of a translation file, which are no '
        'secret values, one word in a natural language among them, nor of '
        'the name of a key in camelCase', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/translations/']),
        'assets/translations/tr.json':
            '{\n  "password": "Şifre",\n'
            '  "forgotPassword": "Şifremi unuttum",\n'
            '  "pin": "PIN kodu",\n  "token_expired": "Oturum2 bitti",\n'
            '  "confirmPassword": "ŞifreyiDoğrulayın",\n'
            '  "accessToken": "userAccessTokenKey"\n}\n',
      });

      expect(result.violations, isEmpty);
      expect(result.files.map((file) => file.path), [
        'assets/translations/tr.json',
        'pubspec.yaml',
      ]);
    });

    test('reports a password of msix_config in the pubspec, with the advice '
        'for the pubspec', () async {
      final result = await _run({
        'pubspec.yaml':
            '${_declaring([])}msix_config:\n'
            '  certificate_password: $_secret\n',
      });

      expect(_placed(result), ['pubspec.yaml:4:25-4:43']);
      expect(
        result.violations.single.message,
        "This is a password bound to 'certificate_password', written into "
        'pubspec.yaml: whoever can read the project has it.',
      );
      expect(
        result.violations.single.howToFix,
        SecretInShippedFile.howToFixInPubspec,
      );
    });

    test('reports the password in the address of a hosted dependency, and '
        'nothing of its scheme, which the lints of the SDK judge', () async {
      final result = await _run({
        'pubspec.yaml':
            '${_declaring([])}dependencies:\n'
            '  shop_client:\n'
            '    hosted: http://reader:$_secret@pub.shop.dev\n'
            '    version: ^1.0.0\n',
      });

      expect(_placed(result), ['pubspec.yaml:5:27-5:45']);
      expect(
        result.violations.single.message,
        'This is a password in the address of a URL, written into '
        'pubspec.yaml: whoever can read the project has it.',
      );
    });

    test('says nothing of an address with a user and no password, nor of '
        'one whose password is filled in when it is used', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/sentry.txt':
            'https://a1b2c3d4e5f6@o1.ingest.sentry.io/1\n'
            r'https://reader:${PUB_TOKEN}@pub.shop.dev'
            '\n',
      });

      expect(result.violations, isEmpty);
    });

    test('says nothing of a dependency whose name ends with a credential '
        'word', () async {
      final result = await _run({
        'pubspec.yaml':
            '${_declaring([])}dependencies:\n'
            '  flutter_otp: 0.3.20-beta\n'
            '  sms_token: 2.10.0-dev.11\n',
      });

      expect(result.violations, isEmpty);
    });

    test('reports a credential of a known shape in any text file, once where '
        'a credential name binds it as well', () async {
      final github = ['gh', 'p_', _filled('aB3dE', 36)].join();
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/notes.txt': 'The bot pushes with $github.\n',
        'assets/.env': 'GITHUB_TOKEN=$github\n',
      });

      expect(_placed(result), [
        'assets/.env:1:14-1:54',
        'assets/notes.txt:1:21-1:61',
      ]);
      expect(result.violations.map((violation) => violation.message), [
        'This is a GitHub token in a file the app ships: whoever has the '
            'app has it.',
        'This is a GitHub token in a file the app ships: whoever has the '
            'app has it.',
      ]);
    });

    test('reports a private key over the lines it spans, and one in a value '
        'of JSON, whose line ends are escaped, at the value', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/key.txt': '${_pem('\n')}\n',
        'assets/service.json':
            '{\n  "id": "shop",\n  "key": "${_pem(r'\n')}"\n}\n',
      });

      expect(_placed(result), [
        'assets/key.txt:1:1-3:26',
        'assets/service.json:3:10-3:132',
      ]);
      expect(
        result.violations.first.message,
        'This is a private key in a file the app ships: whoever has the app '
        'has it.',
      );
    });

    test('reports a key store, and a key file that holds a private key, as '
        'a whole, and nothing of a certificate', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/certs/']),
        'assets/certs/release.jks': 'key store',
        'assets/certs/client.p12': 'key store',
        'assets/certs/client.pem': '${_pem('\n')}\n',
        'assets/certs/server.pem':
            '-----BEGIN CERTIFICATE-----\n'
            '${_filled('MIIEow+/Ab3', 64)}\n'
            '-----END CERTIFICATE-----\n',
      });

      expect(_placed(result), [
        'assets/certs/client.p12:1:1-1:1',
        'assets/certs/client.pem:1:1-1:1',
        'assets/certs/release.jks:1:1-1:1',
      ]);
      expect(result.violations.map((violation) => violation.message), [
        'This is a key store, shipped as an asset: whoever has the app has '
            'the keys in it.',
        'This is a private key, shipped as an asset: whoever has the app '
            'has it.',
        'This is a key store, shipped as an asset: whoever has the app has '
            'the keys in it.',
      ]);
      expect(result.violations.map((violation) => violation.isOfWholeFile), [
        true,
        true,
        true,
      ]);
    });

    test('says nothing of a key that is public by design, under any '
        'name', () async {
      final firebase = ['AI', 'za', _filled('Sy9_aZ-', 35)].join();
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/keys.json': jsonEncode({
          'apiKey': firebase,
          'stripe_api_key': ['pk', '_live_', _filled('aZ9', 24)].join(),
          'revenuecat_api_key': ['ap', 'pl_', _filled('aZ9', 24)].join(),
          'supabase_token': _anonymousKey(),
          'posthog_api_key': ['ph', 'c_', _filled('aZ9', 43)].join(),
          'certificatePin': ['sha', '256/', _filled('k3Xn+/Y', 43), '='].join(),
          'mixpanelToken': _filled('0a1b2c3d4e5f6', 32),
        }),
        'assets/.env': 'GOOGLE_API_KEY=$firebase\n',
      });

      expect(result.violations, isEmpty);
    });

    test('reads no image and no font, reads no binary file, and does not '
        'judge a text file larger than 1 MB, which it names', () async {
      final github = ['gh', 'p_', _filled('aB3dE', 36)].join();
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/logo.png': 'API_SECRET=$_secret $github',
        'assets/Roboto.ttf': 'API_SECRET=$_secret $github',
        'assets/large.json': '{"token": "$_secret", "a": "${'x' * 2000000}"}',
      });
      await _writeBytes(result, 'assets/sound.bin', [
        ...utf8.encode('${'x' * 10} $github'),
        0,
        ...List.filled(2000000, 65),
      ]);
      await _writeBytes(result, 'assets/small.bin', [
        0,
        ...utf8.encode(' $github'),
      ]);
      final again = await _rerun(result);

      expect(again.violations, isEmpty);
      expect(again.projectFiles?.notChecked, {'assets/large.json'});
      expect(again.projectFiles?.whyNotChecked, [
        '`assets/large.json` is larger than 1 MB, so no check judged it.',
      ]);
      expect(again.files.map((file) => file.path), [
        'assets/small.bin',
        'assets/sound.bin',
        'pubspec.yaml',
      ]);
    });

    test('opens no file of a declared directory that is no regular file, '
        'a named pipe or a device, and names each', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/.env': 'API_SECRET=$_secret\n',
      });
      final root = _roots[result] ?? '';
      final made = Process.runSync('mkfifo', [p.join(root, 'assets/pipe.env')]);
      expect(made.exitCode, 0, reason: '${made.stderr}');
      Link(p.join(root, 'assets/null.json')).createSync('/dev/null');
      final again = await _rerun(result);

      expect(_placed(again), ['assets/.env:1:12-1:30']);
      expect(again.projectFiles?.whyNotChecked, [
        '`assets/null.json` is no regular file, such as a named pipe or a '
            'device, so no check judged it.',
        '`assets/pipe.env` is no regular file, such as a named pipe or a '
            'device, so no check judged it.',
      ]);
    }, testOn: '!windows');

    test('does not judge a JSON or YAML file that cannot be read, and names '
        'it', () async {
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/twice.json': '{"token": "$_secret", "token": "$_secret"}',
        'assets/broken.yaml': 'token: [$_secret\n',
      });

      expect(result.violations, isEmpty);
      expect(result.projectFiles?.whyNotChecked, [
        '`assets/broken.yaml` is not valid YAML, so no check judged it.',
        '`assets/twice.json` is not valid JSON, so no check judged it.',
      ]);
    });

    test('judges no file where the pubspec says nothing of what ships, as '
        'where it is not valid YAML or holds no map, and says why', () async {
      final files = {'assets/.env': 'API_SECRET=$_secret\n'};
      final invalid = await _run({
        ...files,
        'pubspec.yaml': 'name: app\nflutter:\n  assets: [assets/\n',
      });
      final list = await _run({...files, 'pubspec.yaml': '- assets/\n'});

      for (final result in [invalid, list]) {
        expect(result.violations, isEmpty);
        expect(result.projectFiles?.judgedNoFile, {'secret_in_shipped_file'});
        expect(result.files, isEmpty);
      }
      expect(
        [
          ...?invalid.projectFiles?.whyNotChecked,
          ...?list.projectFiles?.whyNotChecked,
        ],
        [
          '`pubspec.yaml` is not valid YAML, so it is not known which files '
              'the app ships: no check judged them, and the baseline keeps the '
              'entries of secret_in_shipped_file.',
          '`pubspec.yaml` holds no YAML map, so it is not known which files '
              'the app ships: no check judged them, and the baseline keeps the '
              'entries of secret_in_shipped_file.',
        ],
      );
    });

    test('reads a JSON file that holds no word of a credential name and no '
        'escape by its text alone, as a document only where it does, so '
        'that what a value escapes is found', () async {
      final github = ['gh', 'p_', _filled('aB3dE', 36)].join();
      final webhook = [
        r'https:\/\/hooks.slack.com\/services\/T',
        _filled('A0B1C2', 9),
        r'\/B',
        _filled('D3E4F5', 9),
        r'\/',
        _filled('xY7zQ', 24),
      ].join();
      final result = await _run({
        'pubspec.yaml': _declaring(['assets/']),
        'assets/cut.json': '{"nm": "Spinner", "bot": "$github", "op": [1,\n',
        'assets/hooks.json': '{"hook": "$webhook"}\n',
      });

      expect(_placed(result), [
        'assets/cut.json:1:27-1:67',
        'assets/hooks.json:1:10-1:97',
      ]);
      expect(
        result.violations.last.message,
        'This is a Slack webhook URL in a file the app ships: whoever has the '
        'app has it.',
      );
      expect(result.projectFiles?.whyNotChecked, isEmpty);
    });

    test('gives a result a fingerprint that changes with its value and the '
        'keys down to it, not with the text around it, and holds no '
        'secret', () async {
      Future<Fingerprint> fingerprintOf(String path, String text) async =>
          (await _run({
            'pubspec.yaml': _declaring([path]),
            path: text,
          })).violations.single.fingerprint;
      final env = await fingerprintOf('.env', 'API_SECRET=$_secret\n');
      final json = await fingerprintOf(
        'a.json',
        '{"api": {"secret": "$_secret"}}',
      );

      expect(
        await fingerprintOf('.env', 'API_SECRET=${_secret}9\n'),
        isNot(env),
      );
      expect(await fingerprintOf('.env', 'API_SECRET=$_secret # it\n'), env);
      expect(
        await fingerprintOf(
          'a.json',
          '{"api": {"secret": "$_secret",\n'
              '"retries": 3}}',
        ),
        json,
      );
      expect(
        await fingerprintOf('a.json', '{"web": {"secret": "$_secret"}}'),
        isNot(json),
      );
      expect(
        [env.lineDigest, env.published, json.lineDigest].join(' '),
        isNot(contains(_secret)),
      );
    });

    test('is the first of the project-file checks that exist', () {
      expect(projectFileAnalyses.first, isA<SecretInShippedFile>());
      expect(
        ProjectFileChecks(Engine(rules: ruleRegistry)).names.first,
        'secret_in_shipped_file',
      );
    });
  });
}

/// A secret value of no provider's shape.
const _secret = 'Q7vX2mLp9sKd4RtZwB';

/// [part] repeated to [length] characters.
String _filled(String part, int length) =>
    (part * (length ~/ part.length + 1)).substring(0, length);

/// A private key of the PEM format, its lines parted by [newLine], made
/// here from its parts.
String _pem(String newLine) => [
  '-' * 5,
  'BEGIN PRIVATE KEY',
  '-' * 5,
  newLine,
  _filled('MIIEow+/Ab3', 64),
  newLine,
  '-' * 5,
  'END PRIVATE KEY',
  '-' * 5,
].join();

/// The anonymous key of a Supabase project, a JSON web token that bears no
/// service role, made here from its parts.
String _anonymousKey() {
  String part(Object? json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return [
    part({'alg': 'HS256', 'typ': 'JWT'}),
    part({'iss': 'supabase', 'role': 'anon'}),
    _filled('Sg9x', 43),
  ].join('.');
}

/// The pubspec of an application that declares [entries] under
/// `flutter: assets:`, or no `flutter:` section where there are none.
String _declaring(List<String> entries) => [
  'name: app',
  'publish_to: none',
  if (entries.isNotEmpty) ...['flutter:', '  assets:'],
  for (final entry in entries) '    - $entry',
  '',
].join('\n');

/// The projects that [_run] made, by the results of their runs.
final _roots = Expando<String>();

/// Runs `secret_in_shipped_file` on a temporary project made of [files],
/// which adopts the core preset, the least of them.
Future<AssayResult> _run(Map<String, String> files) async => _runIn(
  await temporaryProject({
    'analysis_options.yaml': 'include: package:assay_lints/core.yaml\n',
    ...files,
  }),
);

/// Runs `secret_in_shipped_file` again on the project that [result] was
/// made of.
Future<AssayResult> _rerun(AssayResult result) => _runIn(_roots[result] ?? '');

Future<AssayResult> _runIn(String root) async {
  final project = Project(root);
  addTearDown(project.dispose);
  final result = await ProjectFileChecks(Engine(rules: ruleRegistry)).run(
    project,
    project.readConfiguration(ruleRegistry),
    only: const {'secret_in_shipped_file'},
  );
  _roots[result] = root;
  return result;
}

/// Writes [bytes] to the file at [path] of the project that [result] was
/// made of.
Future<void> _writeBytes(AssayResult result, String path, List<int> bytes) =>
    File(p.join(_roots[result] ?? '', path)).writeAsBytes(bytes);

/// Each violation of [result] as `<file>:<range>`.
List<String> _placed(AssayResult result) => [
  for (final violation in result.violations)
    '${violation.file}:${violation.range}',
];
