/// The asset check `unused_assets` on small projects on disk, read with
/// the real analyzer: which declared assets no Dart source names.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('unused_assets, in an application marked publish_to: none,', () {
    late Set<String> unused;
    late Map<String, Object?> result;

    setUpAll(() async {
      result = await _assets(_application);
      unused = _unusedIn(result);
    });

    test('reports an asset named nowhere, and one named only in a '
        'comment', () {
      expect(unused, contains('assets/images/nowhere.png'));
      expect(unused, contains('assets/images/commented.png'));
    });

    test('reports an asset once, at its base file, although it has '
        'variants', () {
      expect(unused.where((file) => file.contains('nowhere')), [
        'assets/images/nowhere.png',
      ]);
    });

    test('reports an asset whose generated accessor nothing calls, although '
        'a generated list names the accessor', () {
      expect(unused, contains('assets/icons/stale.png'));
    });

    test('takes a file whose first comment says that it is generated and not '
        'to be edited for generated code, whatever its name', () {
      expect(unused, contains('assets/images/banner.png'));
    });

    test('reports a file of a directory that an interpolated path addresses '
        'when it does not end as that path ends', () {
      expect(unused, contains('assets/flags/readme.txt'));
    });

    test('reports nothing else', () {
      expect(unused, {
        'assets/flags/readme.txt',
        'assets/icons/stale.png',
        'assets/images/banner.png',
        'assets/images/commented.png',
        'assets/images/nowhere.png',
      });
    });

    test('counts a string constant equal to the path, in the code of the '
        'application and in a test', () {
      expect(unused, isNot(contains('assets/images/used.png')));
      expect(unused, isNot(contains('assets/images/tested.png')));
    });

    test('counts a path that names a variant as naming its asset', () {
      expect(unused, isNot(contains('assets/images/by_variant.png')));
    });

    test("counts a path through packages/<the package's name>/", () {
      expect(unused, isNot(contains('assets/images/by_package.png')));
    });

    test('counts a path built of constants, and one built with +', () {
      expect(unused, isNot(contains('assets/sounds/click.mp3')));
      expect(unused, isNot(contains('assets/sounds/beep.mp3')));
    });

    test('counts a generated accessor that the application calls', () {
      expect(unused, isNot(contains('assets/icons/home.png')));
    });

    test('counts the files of a directory that an interpolated path '
        'addresses by its constant parts', () {
      expect(unused, isNot(contains('assets/flags/de.png')));
      expect(unused, isNot(contains('assets/flags/fr.png')));
    });

    test('counts a path that the pubspec names outside flutter: '
        'assets:', () {
      expect(unused, isNot(contains('assets/icon/app_icon.png')));
    });

    test('counts a string of a file that does not compile', () {
      expect(unused, isNot(contains('assets/images/from_broken.png')));
    });

    test('reports no font', () {
      expect(unused.where((file) => file.startsWith('fonts/')), isEmpty);
    });

    test('places no result in a path that assay.exclude covers, nor in one '
        "that the check's own exclude covers", () {
      expect(unused, isNot(contains('assets/drafts/sketch.png')));
      expect(unused, isNot(contains('assets/legacy/old.png')));
    });

    test('gives each result the source assets, the advisory tier, the start '
        'of the file as its place, a message that names the asset, how to '
        'fix it and a fingerprint of the empty line', () {
      final violation = jsonObjects(result['violations']).firstWhere(
        (violation) => violation['file'] == 'assets/images/nowhere.png',
      );
      final fingerprint = fingerprintsOf([
        (rule: 'unused_assets', file: 'assets/images/nowhere.png', line: ''),
      ]).single;

      expect(violation, {
        'rule': 'unused_assets',
        'source': 'assets',
        'tier': 'advisory',
        'file': 'assets/images/nowhere.png',
        'range': {
          'startLine': 1,
          'startColumn': 1,
          'endLine': 1,
          'endColumn': 1,
        },
        'message':
            'No Dart source of the project names the asset '
            '`assets/images/nowhere.png`, nor any of its 2 variants.',
        'howToFix':
            'Delete the file and its variants if nothing needs them, or add '
            "the path to the check's exclude when it is used in a way the "
            'check cannot see.',
        'fingerprint': fingerprint.published,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      });
    });
  });

  group('unused_assets', () {
    test('reports nothing in a publishable package, one with no publish_to '
        'line among them, and reads no Dart file there', () async {
      for (final publishTo in ['', 'publish_to: https://pub.example.com\n']) {
        final result = await _assets({
          'pubspec.yaml':
              'name: temporary_project\n${publishTo}flutter:\n  assets:\n'
              '    - assets/\n',
          'assets/unused.png': 'x',
          'lib/temporary_project.dart': 'int one() => 1;\n',
        });

        expect(_unusedIn(result), isEmpty, reason: publishTo);
        expect(jsonObject(result['assetChecks'])['filesRead'], 0);
      }
    });

    test('reports nothing where the pubspec names no package, so it is not '
        'known whether the package is published, and says so', () async {
      final files = {
        'pubspec.yaml':
            'publish_to: none\nflutter:\n  assets:\n    - assets/\n',
        'assets/unused.png': 'x',
      };

      final result = await _assets(files);
      final console = await _assetsOnTheConsole(files);

      expect(_unusedIn(result), isEmpty);
      expect(titlesIn(console), contains('Not checked'));
      expect(
        unbroken(rowsOfBox(console, 'Not checked').join(' ')),
        allOf(
          contains(
            '`pubspec.yaml` names no package, so it is not known whether the '
            'package is published: `unused_assets` judges no asset.',
          ),
        ),
      );
    });

    test('counts the translation files of easy_localization as named by '
        'the constant path its widget is given, and not those of another '
        'directory', () async {
      final result = await _assets({
        'pubspec.yaml':
            'name: temporary_project\npublish_to: none\nflutter:\n'
            '  assets:\n    - assets/translations/\n    - assets/other/\n',
        '.dart_tool/package_config.json': _packageConfigWith([
          'easy_localization',
          'flutter',
        ]),
        'assets/translations/en.json': '{}',
        'assets/translations/de.json': '{}',
        'assets/other/old.json': '{}',
        'lib/main.dart': '''
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

void main() => runApp(
  EasyLocalization(
    supportedLocales: const [Locale('en'), Locale('de')],
    path: 'assets/translations/',
    child: const Text('home'),
  ),
);
''',
      });

      expect(_unusedIn(result), {'assets/other/old.json'});
    });

    test('counts the translation files of easy_localization as named by '
        'the constant path that a subclass of its widget hands to the '
        'super constructor', () async {
      final result = await _easyAssets('''
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

enum Locales {
  en(Locale('en')),
  de(Locale('de'));

  const Locales(this.locale);

  final Locale locale;
}

final class AppLocalizationWidget extends EasyLocalization {
  AppLocalizationWidget({required super.child, super.key})
    : super(
        supportedLocales: Locales.values.map((e) => e.locale).toList(),
        path: _path,
        fallbackLocale: Locales.en.locale,
      );

  static const _path = 'assets/translations';
}

void main() => runApp(AppLocalizationWidget(child: const Text('home')));
''');

      expect(_unusedIn(result), {'assets/other/old.json'});
    });

    test('counts the translation files of easy_localization as named by '
        'the constant path given to a subclass of its widget that forwards '
        'it as super.path, and through a constructor that redirects to '
        'it', () async {
      final result = await _easyAssets(
        '''
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

class Forwarding extends EasyLocalization {
  Forwarding({required super.child, required super.path})
    : super(supportedLocales: const [Locale('en')]);

  Forwarding.other({required Widget child})
    : this(child: child, path: 'assets/other');

  factory Forwarding.redirected({required Widget child, required String path}) =
      Forwarding;
}

void main() {
  Forwarding(child: const Text('home'), path: 'assets/translations/');
  Forwarding.redirected(child: const Text('home'), path: 'assets/third');
}
''',
        more: {'assets/third/en.json': '{}'},
      );

      expect(_unusedIn(result), isEmpty);
    });

    test('takes no file for named where a subclass of the widget of '
        'easy_localization forwards a path that is not a constant', () async {
      final result = await _easyAssets('''
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

class Forwarding extends EasyLocalization {
  Forwarding({required super.child, required String folder})
    : super(supportedLocales: const [Locale('en')], path: folder);
}

void main() => Forwarding(child: const Text('home'), folder: 'assets/other');
''');

      expect(_unusedIn(result), {
        'assets/other/old.json',
        'assets/translations/de.json',
        'assets/translations/en.json',
      });
    });

    test('reports nothing, with no error, in a package that declares no '
        'asset', () async {
      final result = await _assets({
        'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
        'lib/main.dart': 'void main() {}\n',
      });

      expect(result['violations'], isEmpty);
      expect(result['files'], isEmpty);
    });
  });
}

/// An application marked `publish_to: none` with an asset of each kind
/// the check tells apart.
final Map<String, String> _application = {
  'pubspec.yaml': '''
name: temporary_project
publish_to: none
flutter:
  assets:
    - assets/images/
    - assets/icons/
    - assets/flags/
    - assets/sounds/
    - assets/icon/app_icon.png
    - assets/drafts/sketch.png
    - path: assets/legacy/old.png
  fonts:
    - family: Brand
      fonts:
        - asset: fonts/Brand-Regular.ttf
icons_tool:
  image_path: assets/icon/app_icon.png
''',
  'analysis_options.yaml':
      '''
include: ${developmentVariantAddress('strict')}

assay:
  exclude:
    - "**/*.gen.dart"
    - assets/drafts/**
  assets:
    unused_assets:
      exclude: ["assets/legacy/**"]
''',
  for (final image in [
    'used',
    'tested',
    'commented',
    'nowhere',
    '2.0x/nowhere',
    '3.0x/nowhere',
    'by_variant',
    '2.0x/by_variant',
    'by_package',
    'from_broken',
    'banner',
  ])
    'assets/images/$image.png': 'x',
  'assets/icons/home.png': 'x',
  'assets/icons/stale.png': 'x',
  'assets/flags/de.png': 'x',
  'assets/flags/fr.png': 'x',
  'assets/flags/readme.txt': 'x',
  'assets/sounds/click.mp3': 'x',
  'assets/sounds/beep.mp3': 'x',
  'assets/icon/app_icon.png': 'x',
  'assets/drafts/sketch.png': 'x',
  'assets/legacy/old.png': 'x',
  'fonts/Brand-Regular.ttf': 'x',
  'lib/main.dart': r'''
import 'gen/assets.gen.dart';
import 'sounds.dart';

// The old splash, assets/images/commented.png, is gone.
void main() {
  show('assets/images/used.png');
  show('assets/images/2.0x/by_variant.png');
  show('packages/temporary_project/assets/images/by_package.png');
  show(Assets.icons.home);
  show(flag('de'));
  show(click);
  show(beep);
}

String flag(String code) => 'assets/flags/$code.png';

void show(String path) {}
''',
  'lib/sounds.dart': r'''
const _sounds = 'assets/sounds/';
const click = '${_sounds}click.mp3';
const beep = _sounds + 'beep.mp3';
''',
  'lib/gen/assets.gen.dart': r'''
// GENERATED CODE - DO NOT MODIFY BY HAND

class $AssetsIconsGen {
  const $AssetsIconsGen();

  String get home => 'assets/icons/home.png';

  String get stale => 'assets/icons/stale.png';

  List<String> get values => [home, stale];
}

class Assets {
  const Assets._();

  static const $AssetsIconsGen icons = $AssetsIconsGen();
}
''',
  'lib/generated/images.dart': '''
// Generated file. Do not edit.

abstract final class Images {
  static const banner = 'assets/images/banner.png';
}
''',
  'lib/broken.dart': '''
int broken() => 'assets/images/from_broken.png';
''',
  'test/screen_test.dart': '''
void main() {
  load('assets/images/tested.png');
}

void load(String path) {}
''',
};

/// The JSON result of `assets` in a project made of [files]; with the
/// development variant of `strict` as its options unless they hold some.
Future<Map<String, Object?>> _assets(Map<String, String> files) async {
  final project = await temporaryProject({
    'analysis_options.yaml':
        'include: ${developmentVariantAddress('strict')}\n',
    ...files,
  });
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay([
    'assets',
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect(exitCode, 0, reason: '$err');
  return jsonObject(jsonDecode('$out'));
}

/// The console report of `assets` in a project made of [files], with the
/// development variant of `strict` as its options.
Future<String> _assetsOnTheConsole(Map<String, String> files) async {
  final project = await temporaryProject({
    'analysis_options.yaml':
        'include: ${developmentVariantAddress('strict')}\n',
    ...files,
  });
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay([
    'assets',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect(exitCode, 0, reason: '$err');
  return '$out';
}

/// What `assets` finds in a temporary project with easy_localization whose
/// `lib/main.dart` is [main], with the translation files
/// `assets/translations/en.json` and `de.json`, the file
/// `assets/other/old.json`, and the files [more], all declared as assets.
Future<Map<String, Object?>> _easyAssets(
  String main, {
  Map<String, String> more = const {},
}) => _assets({
  'pubspec.yaml':
      'name: temporary_project\npublish_to: none\nflutter:\n  assets:\n'
      '    - assets/translations/\n    - assets/other/\n'
      '${more.isEmpty ? '' : '    - assets/third/\n'}',
  '.dart_tool/package_config.json': _packageConfigWith([
    'easy_localization',
    'flutter',
  ]),
  'assets/translations/en.json': '{}',
  'assets/translations/de.json': '{}',
  'assets/other/old.json': '{}',
  ...more,
  'lib/main.dart': main,
});

/// The package configuration of a temporary project with the stand-in
/// packages named [standIns] and `assay_lints` among its packages.
String _packageConfigWith(List<String> standIns) => jsonEncode({
  'configVersion': 2,
  'packages': [
    for (final (name, root) in [
      ('assay_lints', presetPackageRoot()),
      for (final standIn in standIns)
        (
          standIn,
          p.join(
            packageRoot(),
            'test',
            'fixtures',
            'stand_in_packages',
            standIn,
          ),
        ),
    ])
      {
        'name': name,
        'rootUri': '${p.toUri(root)}',
        'packageUri': 'lib/',
        'languageVersion': '3.11',
      },
    {
      'name': 'temporary_project',
      'rootUri': '../',
      'packageUri': 'lib/',
      'languageVersion': '3.11',
    },
  ],
});

/// The files that `unused_assets` reports in [result].
Set<String> _unusedIn(Map<String, Object?> result) => {
  for (final violation in jsonObjects(result['violations']))
    if (violation['rule'] == 'unused_assets') jsonText(violation['file']),
};
