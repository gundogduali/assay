/// The cross-file check `unused_l10n` on small projects on disk, judged
/// with the real analyzer: which localization entries nothing in the
/// project uses, of Flutter's localization generator and of
/// easy_localization.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/fixtures.dart';
import '../support/json_schema.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group("unused_l10n, with the classes of Flutter's localization generator "
      'for English and German,', () {
    late Map<String, Object?> result;

    setUpAll(() async {
      result = await _crossFile(await _project('l10n_project'));
    });

    test('reports each entry that nothing uses once, at its declaration in '
        'the generated base class, an entry with a parameter among them', () {
      expect(_placesIn(result), [
        ('lib/l10n/app_localizations.dart', 117, 14, 'unusedEntry'),
        ('lib/l10n/app_localizations.dart', 123, 10, 'greeting'),
      ]);
    });

    test('reports no entry used in a widget, through an extension of the '
        'project, only from a test or only through a per-language '
        'class', () {
      expect(
        _placesIn(result).map((place) => place.$4),
        isNot(
          anyOf(
            contains('title'),
            contains('itemCount'),
            contains('viaExtension'),
            contains('testOnly'),
            contains('overrideOnly'),
          ),
        ),
      );
    });

    test('says in the message and the how-to-fix which key of which ARB '
        'file the entry is generated from', () {
      final violation = _violationsIn(result).first;
      expect(violation['source'], 'cross_file');
      expect(violation['tier'], 'advisory');
      expect(
        violation['message'],
        'Nothing in the project uses `unusedEntry` of the generated '
        'localization class `AppLocalizations`, the key `unusedEntry` of '
        'lib/l10n/app_en.arb.',
      );
      expect(
        violation['howToFix'],
        'Delete `unusedEntry` from lib/l10n/app_en.arb and the other ARB '
        'files if nothing needs it, and generate the localizations again.',
      );
      expect(jsonText(violation['fingerprint']), isNotEmpty);
    });

    test('places its results in the generated class, which the default '
        'assay.exclude covers and the result does not list as judged', () {
      expect([
        for (final file in jsonObjects(result['files'])) file['path'],
      ], isNot(contains('lib/l10n/app_localizations.dart')));
      expect(_placesIn(result), hasLength(2));
    });
  });

  group("unused_l10n, with Flutter's localization generator,", () {
    test('reports the unused entries as well where the project excludes '
        'the generated files with its own assay.exclude', () async {
      final result = await _crossFile(
        await _project(
          'l10n_project',
          options: 'assay:\n  exclude: ["lib/l10n/**"]\n',
        ),
      );

      expect(_entriesIn(result), ['unusedEntry', 'greeting']);
    });

    test('speaks for no entry of the baseline in the generated class while '
        'it does not compile, which the default assay.exclude covers, and '
        'baseline update keeps them', () async {
      final root = await _project('l10n_project');
      await _run(['baseline', 'update', '--add'], root);
      final added = _baselineEntriesOf(root);
      final generated = File(
        p.join(root, 'lib', 'l10n', 'app_localizations.dart'),
      );
      generated.writeAsStringSync(
        generated.readAsStringSync().replaceFirst(
          'final String localeName;',
          'final String;',
        ),
      );

      await _run(['baseline', 'update'], root);

      expect(added, [
        'lib/l10n/app_localizations.dart',
        'lib/l10n/app_localizations.dart',
      ]);
      expect(_baselineEntriesOf(root), added);
    }, tags: ['slow']);

    test("places no result in a path that the check's own exclude "
        'covers', () async {
      final result = await _crossFile(
        await _project(
          'l10n_project',
          options:
              'assay:\n'
              '  cross_file:\n'
              '    unused_l10n:\n'
              '      exclude: ["lib/l10n/**"]\n',
        ),
      );

      expect(_violationsIn(result), isEmpty);
    });

    test('counts a use through a class of the project that extends a '
        'per-language class', () async {
      final result = await _crossFile(
        await _project(
          'l10n_project',
          files: {
            'test/fake_test.dart': r'''
import 'package:l10n_project/l10n/app_localizations_en.dart';
import 'package:test_api/test_api.dart';

class FakeLocalizations extends AppLocalizationsEn {
  @override
  String greeting(String name) => 'Hi $name';
}

void main() {
  test('greets', () {
    expect(FakeLocalizations().greeting('Ada'), 'Hi Ada');
  });
}
''',
          },
        ),
      );

      expect(_entriesIn(result), ['unusedEntry']);
    });

    test('does not count what the generated classes themselves refer '
        'to', () async {
      final german = File(
        p.join(
          fixtureProject('l10n_project'),
          'lib',
          'l10n',
          'app_localizations_de.dart',
        ),
      ).readAsStringSync();
      final result = await _crossFile(
        await _project(
          'l10n_project',
          files: {
            'lib/l10n/app_localizations_de.dart': german.replaceFirst(
              "String get title => 'Demo';",
              'String get title => unusedEntry;',
            ),
          },
        ),
      );

      expect(_entriesIn(result), ['unusedEntry', 'greeting']);
    });

    test('counts a name used on a value of the type dynamic', () async {
      final result = await _crossFile(
        await _project(
          'l10n_project',
          files: {
            'lib/dynamic_use.dart': r'''
import 'package:flutter/widgets.dart';

import 'l10n/app_localizations.dart';

String dynamicUse(BuildContext context) {
  final dynamic strings = AppLocalizations.of(context);
  return '${strings.unusedEntry}';
}
''',
          },
        ),
      );

      expect(_entriesIn(result), ['greeting']);
    });

    test('names the template ARB file that l10n.yaml names, and no file '
        'where there is none', () async {
      final elsewhere = await _crossFile(
        await _project(
          'l10n_project',
          files: {
            'l10n.yaml':
                'arb-dir: lib/l10n\n'
                'template-arb-file: app_de.arb\n',
          },
        ),
      );
      final none = await _crossFile(
        await _project('l10n_project', files: {'l10n.yaml': 'arb-dir: i18n\n'}),
      );

      expect(
        _violationsIn(elsewhere).first['howToFix'],
        startsWith('Delete `unusedEntry` from lib/l10n/app_de.arb and '),
      );
      expect(
        _violationsIn(none).first['message'],
        'Nothing in the project uses `unusedEntry` of the generated '
        'localization class `AppLocalizations`.',
      );
      expect(
        _violationsIn(none).first['howToFix'],
        'Delete `unusedEntry` from the template ARB file and the other ARB '
        'files if nothing needs it, and generate the localizations again.',
      );
    });

    test('reports nothing in a publishable package, whose entries other '
        'packages can use', () async {
      final result = await _crossFile(
        await _project(
          'l10n_project',
          files: {'pubspec.yaml': 'name: l10n_project\n'},
        ),
      );

      expect(_violationsIn(result), isEmpty);
    });

    test('judges no hand-written abstract class of messages', () async {
      final result = await _crossFile(
        await _temporaryProjectOf({
          'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
          'lib/main.dart': '''
import 'messages.dart';

void main() => print(EnglishMessages().title);
''',
          'lib/messages.dart': '''
abstract class Messages {
  String get title;

  String get unused;
}

class EnglishMessages extends Messages {
  @override
  String get title => 'Title';

  @override
  String get unused => 'Unused';
}
''',
        }),
      );

      expect(_violationsIn(result), isEmpty);
    });
  });

  group('unused_l10n, with easy_localization and its translation files in '
      'English and German,', () {
    late Map<String, Object?> result;

    setUpAll(() async {
      result = await _crossFile(await _project('easy_localization_project'));
    });

    test('reports each key that nothing uses once, at the key in the file '
        'of the fallback locale, or in the first file that holds it', () {
      expect(_placesIn(result), [
        ('assets/translations/de.json', 28, 3, 'onlyInGerman'),
        ('assets/translations/en.json', 8, 5, 'home.unusedNested'),
        ('assets/translations/en.json', 23, 3, 'unusedKey'),
        ('assets/translations/en.json', 24, 3, 'unusedPlural'),
      ]);
    });

    test('says which key is unused and where to delete it, in the result '
        'schema', () {
      expect(mismatches(result, readResultSchema()), isEmpty);
      final violation = _violationsIn(result)[1];
      expect(violation['source'], 'cross_file');
      expect(violation['tier'], 'advisory');
      expect(
        violation['message'],
        'Nothing in the project uses the translation key '
        '`home.unusedNested`.',
      );
      expect(
        violation['howToFix'],
        'Delete `home.unusedNested` from every translation file in '
        'assets/translations if nothing needs it.',
      );
    });

    test('counts a key named by a string, by tr, by context.tr, by plural, '
        'only from a test, only through the generated keys class, only '
        'through a link of a text, and one an interpolated key '
        'matches', () {
      expect(
        _entriesIn(result),
        isNot(
          anyOf([
            for (final key in [
              'title',
              'greeting',
              'home.subtitle',
              'items',
              'testKey',
              'profile.name',
              'brand',
              'about',
              'errors.network',
              'errors.timeout',
            ])
              contains(key),
          ]),
        ),
      );
    });

    test('shows a result in a translation file on the console with the '
        'line and column of its key', () async {
      final run = await _run([
        'cross-file',
        'unused_l10n',
      ], await _project('easy_localization_project'));

      expect(
        rowsOfBox(run, 'Violations'),
        containsAllInOrder([
          'assets/translations/en.json  3 violations',
          '!  8:5   unused_l10n  advisory',
          '         Nothing in the project uses the translation key '
              '`home.unusedNested`.',
        ]),
      );
    });
  });

  group('unused_l10n, with easy_localization,', () {
    test(
      'reports in the file of the fallback locale the keys it holds',
      () async {
        final result = await _crossFile(
          await _project(
            'easy_localization_project',
            files: {
              'lib/main.dart': _easyMainOfFixture().replaceFirst(
                "fallbackLocale: const Locale('en')",
                "fallbackLocale: const Locale('de')",
              ),
            },
          ),
        );

        expect(_placesIn(result).map((place) => (place.$1, place.$4)), [
          ('assets/translations/de.json', 'home.unusedNested'),
          ('assets/translations/de.json', 'unusedKey'),
          ('assets/translations/de.json', 'unusedPlural'),
          ('assets/translations/de.json', 'onlyInGerman'),
        ]);
      },
    );

    test('reports nothing where the path of the translation files is not '
        'a constant', () async {
      final result = await _crossFile(
        await _project(
          'easy_localization_project',
          files: {
            'lib/main.dart': _easyMainOfFixture().replaceFirst(
              "path: 'assets/translations'",
              "path: ['assets', 'translations'].join('/')",
            ),
          },
        ),
      );

      expect(_violationsIn(result), isEmpty);
    });

    test('judges the keys where a subclass of the widget hands the path, '
        'a static constant, to the super constructor', () async {
      final result = await _crossFile(
        await _project(
          'easy_localization_project',
          files: {
            'lib/main.dart': _easyMainOfFixture()
                .replaceFirst(
                  RegExp(r'EasyLocalization\(\n.*?\n    \),', dotAll: true),
                  'AppLocalizationWidget(\n'
                  "      child: const Home(code: 'network'),\n"
                  '    ),',
                )
                .replaceFirst('class Home', '''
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

class Home'''),
          },
        ),
      );

      expect(_entriesIn(result).toSet(), {
        'onlyInGerman',
        'home.unusedNested',
        'unusedKey',
        'unusedPlural',
      });
    });

    test('judges the keys where a subclass of the widget forwards the path '
        'as super.path and its own instance creation gives it', () async {
      final result = await _crossFile(
        await _project(
          'easy_localization_project',
          files: {
            'lib/main.dart': _easyMainOfFixture()
                .replaceFirst('EasyLocalization(\n', 'Forwarding(\n')
                .replaceFirst('class Home', '''
class Forwarding extends EasyLocalization {
  Forwarding({
    required super.child,
    required super.supportedLocales,
    required super.path,
    super.fallbackLocale,
  });
}

class Home'''),
          },
        ),
      );

      expect(_placesIn(result).map((place) => (place.$1, place.$4)), [
        ('assets/translations/de.json', 'onlyInGerman'),
        ('assets/translations/en.json', 'home.unusedNested'),
        ('assets/translations/en.json', 'unusedKey'),
        ('assets/translations/en.json', 'unusedPlural'),
      ]);
    });

    test('reads the path from a constant variable', () async {
      final result = await _crossFile(
        await _project(
          'easy_localization_project',
          files: {
            'lib/main.dart': _easyMainOfFixture()
                .replaceFirst(
                  "path: 'assets/translations'",
                  'path: translationsPath',
                )
                .replaceFirst(
                  'Future<void> main()',
                  "const translationsPath = 'assets/translations';\n\n"
                      'Future<void> main()',
                ),
          },
        ),
      );

      expect(_entriesIn(result), hasLength(4));
    });

    test('lets no string with interpolations that names no key keep a key '
        'alive', () async {
      final result = await _crossFile(
        await _project(
          'easy_localization_project',
          files: {
            'lib/counts.dart': r'''
List<String> counts(int count, String name) => [
  '${name}Plural',
  '$count.$name',
  '$count unusedKey',
];
''',
          },
        ),
      );

      expect(
        _entriesIn(result),
        containsAll(['home.unusedNested', 'unusedKey', 'unusedPlural']),
      );
    });

    test('counts a key built with + of a constant part and a part that is '
        'not constant as one built by interpolation, and lets no sum that '
        'names no key keep one alive', () async {
      final result = await _crossFile(
        await _project(
          'easy_localization_project',
          files: {
            'lib/main.dart': _easyMainOfFixture()
                .replaceFirst(
                  r"'errors.$code'.tr(),",
                  "('errors.' + code).tr(),",
                )
                .replaceFirst(
                  "'about'.tr(),",
                  "'about'.tr(), 'unused' + code,",
                ),
          },
        ),
      );

      expect(
        _entriesIn(result),
        allOf(
          isNot(contains('errors.network')),
          isNot(contains('errors.timeout')),
          containsAll(['unusedKey', 'unusedPlural']),
        ),
      );
    });

    test('keeps every key nested in a key that a string names', () async {
      final result = await _crossFile(
        await _project(
          'easy_localization_project',
          files: {'lib/section.dart': "const section = 'home';\n"},
        ),
      );

      expect(_entriesIn(result), isNot(contains('home.unusedNested')));
    });
  });

  group('unused_l10n, with easy_localization, where a translation file '
      'cannot be read,', () {
    late String root;

    setUp(() async {
      root = await _project('easy_localization_project');
    });

    void breakEnglish() => File(
      p.join(root, 'assets', 'translations', 'en.json'),
    ).writeAsStringSync('{"title": "Demo",, "greeting": "Hello"}');

    test('reports no key of its directory, since which key is used where '
        'cannot be known', () async {
      breakEnglish();

      expect(_violationsIn(await _crossFile(root)), isEmpty);
    });

    test('takes a file nested more than 100 deep for one that cannot be '
        'read, and runs all the same on one nested 10,000 deep', () async {
      File(
        p.join(root, 'assets', 'translations', 'deep.json'),
      ).writeAsStringSync(
        '{"used": "u", ${'"a": {' * 10000}"leaf": "x"${'}' * 10000}}',
      );

      final result = await _crossFile(root);

      expect(_violationsIn(result), isEmpty);
      expect(jsonObject(result['crossFileChecks'])['checks'], [
        {'name': 'unused_l10n', 'status': 'ran'},
      ]);
    });

    test('speaks for no entry of the baseline in a translation file of its '
        'directory, which baseline update keeps', () async {
      await _run(['baseline', 'update', '--add'], root);
      final added = _baselineEntriesOf(root);
      breakEnglish();

      await _run(['baseline', 'update'], root);

      expect(added, containsAll(['assets/translations/en.json']));
      expect(_baselineEntriesOf(root), added);
    }, tags: ['slow']);
  });

  group('unused_l10n', () {
    test('runs with the other checks when no check is named, and alone when '
        'it is named', () async {
      final project = await _project('l10n_project');

      final all = jsonObject(
        jsonDecode(await _run(['cross-file', '--reporter', 'json'], project)),
      );
      final alone = await _crossFile(project);

      expect(jsonObject(all['crossFileChecks'])['checks'], [
        {'name': 'unused_code', 'status': 'ran'},
        {'name': 'unused_files', 'status': 'ran'},
        {'name': 'unused_l10n', 'status': 'ran'},
        {'name': 'unnecessary_nullable', 'status': 'ran'},
        {'name': 'duplicated_code', 'status': 'ran'},
      ]);
      expect(_entriesIn(all), ['unusedEntry', 'greeting']);
      expect(jsonObject(alone['crossFileChecks'])['checks'], [
        {'name': 'unused_l10n', 'status': 'ran'},
      ]);
      expect(
        {
          for (final violation in jsonObjects(alone['violations']))
            violation['rule'],
        },
        {'unused_l10n'},
      );
    });

    test('runs not at all when the configuration switches it off, named or '
        'not', () async {
      final project = await _project(
        'l10n_project',
        options: 'assay:\n  cross_file:\n    unused_l10n: false\n',
      );

      final named = await _crossFile(project);
      final all = jsonObject(
        jsonDecode(await _run(['cross-file', '--reporter', 'json'], project)),
      );

      expect(jsonObject(named['crossFileChecks'])['checks'], [
        {'name': 'unused_l10n', 'status': 'off'},
      ]);
      expect(_violationsIn(named), isEmpty);
      expect(_violationsIn(all), isEmpty);
    });

    test('reports nothing and does not fail in a project that does not '
        'localize', () async {
      final result = await _crossFile(
        await _temporaryProjectOf({
          'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
          'lib/main.dart': "void main() => print('title');\n",
        }),
      );

      expect(_violationsIn(result), isEmpty);
      expect(jsonObject(result['crossFileChecks'])['checks'], [
        {'name': 'unused_l10n', 'status': 'ran'},
      ]);
    });

    test('judges both ways of localizing in a project that uses '
        'both', () async {
      final easy = _filesOf('easy_localization_project');
      final result = await _crossFile(
        await _project(
          'l10n_project',
          files: {
            for (final MapEntry(:key, :value) in easy.entries)
              if (key != 'pubspec.yaml')
                key == 'lib/main.dart' ? 'lib/main_easy.dart' : key: value,
          },
        ),
      );

      expect(_entriesIn(result), [
        'onlyInGerman',
        'home.unusedNested',
        'unusedKey',
        'unusedPlural',
        'unusedEntry',
        'greeting',
      ]);
    });
  });
}

/// The stand-in packages a localized fixture project takes in place of
/// Flutter, its localizations, intl, easy_localization and a test
/// framework.
const _standIns = [
  'easy_localization',
  'flutter',
  'flutter_localizations',
  'intl',
  'test_api',
];

/// The files of the fixture project named [fixture], each text by its path
/// relative to the fixture, with forward slashes.
Map<String, String> _filesOf(String fixture) {
  final root = fixtureProject(fixture);
  return {
    for (final file in Directory(root).listSync(recursive: true))
      if (file is File)
        p.posix.joinAll(p.split(p.relative(file.path, from: root))): file
            .readAsStringSync(),
  };
}

String _easyMainOfFixture() =>
    _filesOf('easy_localization_project')['lib/main.dart'] ?? '';

/// A copy of the fixture project named [fixture] in a temporary directory,
/// with [files] over its own, and with the development variant of
/// `strict` as its options with [options] below the include.
Future<String> _project(
  String fixture, {
  Map<String, String> files = const {},
  String options = '',
}) => _temporaryProjectOf(
  {..._filesOf(fixture), ...files},
  options: options,
  name: fixture,
);

/// A project in a temporary directory made of [files], named [name], with
/// the stand-in packages among its packages, and the development variant
/// of `strict` as its options with [options] below the include.
Future<String> _temporaryProjectOf(
  Map<String, String> files, {
  String options = '',
  String name = 'temporary_project',
}) => temporaryProject({
  'analysis_options.yaml':
      'include: ${developmentVariantAddress('strict')}\n$options',
  '.dart_tool/package_config.json': jsonEncode({
    'configVersion': 2,
    'packages': [
      for (final (package, root) in [
        ('assay_lints', presetPackageRoot()),
        for (final standIn in _standIns)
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
          'name': package,
          'rootUri': '${p.toUri(root)}',
          'packageUri': 'lib/',
          'languageVersion': '3.11',
        },
      {
        'name': name,
        'rootUri': '../',
        'packageUri': 'lib/',
        'languageVersion': '3.11',
      },
    ],
  }),
  ...files,
});

/// The output of the command-line program run with [arguments] in
/// [project], which ends with 0.
Future<String> _run(List<String> arguments, String project) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay(
    arguments,
    CommandEnvironment(workingDirectory: project, out: out, err: err),
  );
  expect(exitCode, 0, reason: '$err');
  return '$out';
}

/// The file of each entry of the baseline of [project] that is of
/// `unused_l10n`.
List<String> _baselineEntriesOf(String project) => [
  for (final entry in Baseline.parse(
    File(p.join(project, Baseline.fileName)).readAsStringSync(),
  ).entries)
    if (entry.rule == 'unused_l10n') entry.file,
];

/// The JSON result of `cross-file unused_l10n` in [project].
Future<Map<String, Object?>> _crossFile(String project) async => jsonObject(
  jsonDecode(
    await _run(['cross-file', 'unused_l10n', '--reporter', 'json'], project),
  ),
);

List<Map<String, Object?>> _violationsIn(Map<String, Object?> result) => [
  for (final violation in jsonObjects(result['violations']))
    if (violation['rule'] == 'unused_l10n') violation,
];

/// The file, line and column of each result in [result], with the entry
/// its message names.
List<(Object?, Object?, Object?, String)> _placesIn(
  Map<String, Object?> result,
) => [
  for (final violation in _violationsIn(result))
    (
      violation['file'],
      jsonObject(violation['range'])['startLine'],
      jsonObject(violation['range'])['startColumn'],
      _entryOf(violation),
    ),
];

/// The entry each result in [result] names, in the order of the results.
List<String> _entriesIn(Map<String, Object?> result) => [
  for (final violation in _violationsIn(result)) _entryOf(violation),
];

String _entryOf(Map<String, Object?> violation) =>
    RegExp('`([^`]+)`').firstMatch(jsonText(violation['message']))?.group(1) ??
    '';
