/// The cross-file check `unused_files` on small projects on disk, judged
/// with the real analyzer: which Dart files no entry point reaches.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('unused_files, in an application marked publish_to: none,', () {
    late Set<String> unused;
    late Map<String, Object?> result;

    setUpAll(() async {
      result = await _crossFile(_application);
      unused = _unusedIn(result);
    });

    test('reports a file that no entry point reaches, and a cycle of files '
        'that only reach each other', () {
      expect(unused, containsAll(['lib/unused.dart', 'lib/unused_too.dart']));
    });

    test('reports a public library, for an application has no public API '
        'to protect', () {
      expect(unused, contains('lib/public_api.dart'));
    });

    test('reports a file of the test side that no test reaches', () {
      expect(unused, contains('test/stray_helper.dart'));
    });

    test('reports nothing else', () {
      expect(unused, {
        'lib/public_api.dart',
        'lib/unused.dart',
        'lib/unused_too.dart',
        'test/stray_helper.dart',
      });
    });

    test('takes a file with a main function for an entry point, wherever '
        'it is', () {
      expect(unused, isNot(contains('bin/tool.dart')));
      expect(unused, isNot(contains('tool/seed.dart')));
    });

    test('takes lib/main.dart and lib/main_<flavour>.dart for entry points, '
        'with a main function or without one', () {
      expect(unused, isNot(contains('lib/main.dart')));
      expect(unused, isNot(contains('lib/main_staging.dart')));
    });

    test("takes flutter_test_config.dart, which Flutter's test runner loads "
        'by itself, for an entry point', () {
      expect(unused, isNot(contains('test/flutter_test_config.dart')));
    });

    test("takes a file with a declaration that @pragma('vm:entry-point') "
        'keeps for an entry point', () {
      expect(unused, isNot(contains('lib/background.dart')));
    });

    test('follows a part, from the library to it', () {
      expect(unused, isNot(contains('lib/app_part.dart')));
    });

    test('follows an export', () {
      expect(unused, isNot(contains('lib/exported.dart')));
    });

    test('follows every branch of an import that depends on the platform', () {
      expect(unused, isNot(contains('lib/platform/io.dart')));
      expect(unused, isNot(contains('lib/platform/web.dart')));
    });

    test('counts a use from a test as a use', () {
      expect(unused, isNot(contains('lib/only_tested.dart')));
      expect(unused, isNot(contains('test/helpers.dart')));
    });

    test('follows a generated file that the default excluded paths cover, '
        'and reports nothing in such a file', () {
      expect(unused, isNot(contains('lib/screens/home.dart')));
      expect(unused, isNot(contains('lib/stale.g.dart')));
    });

    test('places no result in a path that analyzer.exclude covers, nor in '
        "one that the check's own exclude covers", () {
      expect(unused, isNot(contains('lib/scratch/draft.dart')));
      expect(unused, isNot(contains('lib/legacy/old.dart')));
    });

    test('lists a file that does not compile as not judged, and reports '
        'nothing that only such a file reaches', () {
      expect(unused, isNot(contains('lib/broken.dart')));
      expect(unused, isNot(contains('lib/behind_broken.dart')));
      expect(
        jsonObjects(
          result['files'],
        ).where((file) => file['status'] == 'not_judged').map((f) => f['path']),
        ['lib/broken.dart'],
      );
    });

    test('gives each result the source cross_file, the advisory tier, the '
        'start of the file as its place, a message, how to fix it and a '
        'fingerprint of the empty line', () {
      final violation = _violationsIn(
        result,
      ).firstWhere((violation) => violation['file'] == 'lib/unused.dart');
      final fingerprint = fingerprintsOf([
        (rule: 'unused_files', file: 'lib/unused.dart', line: ''),
      ]).single;

      expect(violation, {
        'rule': 'unused_files',
        'source': 'cross_file',
        'tier': 'advisory',
        'file': 'lib/unused.dart',
        'range': {
          'startLine': 1,
          'startColumn': 1,
          'endLine': 1,
          'endColumn': 1,
        },
        'message':
            'No entry point reaches this file through imports, exports or '
            'parts.',
        'howToFix':
            'Delete the file if nothing needs it, or import it where it is '
            'used.',
        'fingerprint': fingerprint.published,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      });
    });
  });

  group('unused_files, in a publishable package,', () {
    test('takes the public libraries for entry points, and reports a file '
        'in lib/src that none of them reaches', () async {
      final unused = _unusedIn(await _crossFile(_package('')));

      expect(unused, {'lib/src/dead.dart'});
    });

    test('counts a package with no publish_to line as publishable, and one '
        'that is published elsewhere', () async {
      final elsewhere = _unusedIn(
        await _crossFile(_package('publish_to: https://pub.example.com\n')),
      );

      expect(elsewhere, {'lib/src/dead.dart'});
    });

    test('takes the public libraries of a project that is one member of a '
        'pub workspace whose root is above it for entry points, for the '
        'other members use them', () async {
      final unused = _unusedIn(
        await _crossFile(_package('publish_to: none\nresolution: workspace\n')),
      );

      expect(unused, {'lib/src/dead.dart'});
    });

    test('takes the public libraries of a nested package by its own '
        'pubspec', () async {
      final unused = _unusedIn(
        await _crossFile({
          'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
          'lib/main.dart': 'void main() {}\n',
          'packages/inner/pubspec.yaml': 'name: inner\n',
          'packages/inner/lib/inner.dart': 'int inner() => 1;\n',
          'packages/inner/lib/src/dead.dart': 'int dead() => 1;\n',
        }),
      );

      expect(unused, {'packages/inner/lib/src/dead.dart'});
    });

    test('follows a package: address of a nested package of the project '
        'whose packages were not fetched, by the name its pubspec gives, to '
        'its lib/ directory', () async {
      final result = await _crossFile({
        'pubspec.yaml': 'name: temporary_project\n',
        'lib/temporary_project.dart': 'void main() {}\n',
        'example/pubspec.yaml': 'name: ex\npublish_to: none\n',
        'example/lib/main.dart':
            "import 'package:ex/src/helper.dart';\n"
            '\n'
            'void main() => helper();\n',
        'example/lib/src/helper.dart': 'void helper() {}\n',
        'example/lib/src/dead.dart': 'void dead() {}\n',
      });

      expect(_unusedIn(result), {'example/lib/src/dead.dart'});
    });
  });
}

/// An application marked `publish_to: none` with a file of each kind the
/// check tells apart.
final Map<String, String> _application = {
  'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
  'analysis_options.yaml': _options,
  'bin/tool.dart': 'void main() {}\n',
  'tool/seed.dart': 'void main(List<String> arguments) {}\n',
  'lib/main.dart': '''
import 'app.dart';
import 'router.gen.dart';

void main() => run(route);
''',
  'lib/main_staging.dart': '''
import 'app.dart';

void start() => run(0);
''',
  'lib/app.dart': '''
import 'platform/io.dart' if (dart.library.js_interop) 'platform/web.dart';

export 'exported.dart';

part 'app_part.dart';

void run(int route) => print(platform + partName + route.toString());
''',
  'lib/app_part.dart': '''
part of 'app.dart';

const partName = 'part';
''',
  'lib/exported.dart': 'const exported = 1;\n',
  'lib/platform/io.dart': "const platform = 'io';\n",
  'lib/platform/web.dart': "const platform = 'web';\n",
  'lib/router.gen.dart': '''
import 'screens/home.dart';

const route = home;
''',
  'lib/screens/home.dart': 'const home = 1;\n',
  'lib/stale.g.dart': 'const stale = 1;\n',
  'lib/background.dart': '''
@pragma('vm:entry-point')
void callback() {}
''',
  'lib/only_tested.dart': 'int tested() => 1;\n',
  'lib/public_api.dart': 'int api() => 1;\n',
  'lib/unused.dart': '''
import 'unused_too.dart';

int unused() => unusedToo();
''',
  'lib/unused_too.dart': '''
import 'unused.dart';

int unusedToo() => unused();
''',
  'lib/broken.dart': '''
import 'behind_broken.dart';

int broken() => 'not a number';
''',
  'lib/behind_broken.dart': 'int behind() => 1;\n',
  'lib/scratch/draft.dart': 'int draft() => 1;\n',
  'lib/legacy/old.dart': 'int old() => 1;\n',
  'test/only_tested_test.dart': '''
import 'package:temporary_project/only_tested.dart';

import 'helpers.dart';

void main() => check(tested());
''',
  'test/helpers.dart': 'void check(int value) {}\n',
  'test/stray_helper.dart': 'void stray() {}\n',
  'test/flutter_test_config.dart': '''
import 'dart:async';

Future<void> testExecutable(FutureOr<void> Function() testMain) async =>
    testMain();
''',
};

/// The options of [_application]: the development variant of `strict`,
/// with a path that the analyzer excludes and one that the check excludes.
final _options =
    '''
include: ${developmentVariantAddress('strict')}

analyzer:
  exclude:
    - lib/scratch/**

assay:
  cross_file:
    unused_files:
      exclude: ["lib/legacy/**"]
''';

/// A package with a public library that reaches one file of `lib/src` and
/// not another; [publishTo] is its `publish_to` line, or empty.
Map<String, String> _package(String publishTo) => {
  'pubspec.yaml': 'name: temporary_project\n$publishTo',
  'lib/temporary_project.dart': "export 'src/used.dart';\n",
  'lib/src/used.dart': 'int used() => 1;\n',
  'lib/src/dead.dart': 'int dead() => 1;\n',
};

/// The JSON result of `cross-file` in a project made of [files]; with the
/// development variant of `strict` as its options unless they hold some.
Future<Map<String, Object?>> _crossFile(Map<String, String> files) async {
  final project = await temporaryProject({
    'analysis_options.yaml':
        'include: ${developmentVariantAddress('strict')}\n',
    ...files,
  });
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay([
    'cross-file',
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect(exitCode, 0, reason: '$err');
  return jsonObject(jsonDecode('$out'));
}

List<Map<String, Object?>> _violationsIn(Map<String, Object?> result) =>
    jsonObjects(result['violations']);

/// The files that `unused_files` reports in [result].
Set<String> _unusedIn(Map<String, Object?> result) => {
  for (final violation in _violationsIn(result))
    if (violation['rule'] == 'unused_files') jsonText(violation['file']),
};
