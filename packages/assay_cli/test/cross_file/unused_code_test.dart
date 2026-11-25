/// The cross-file check `unused_code` on small projects on disk, judged
/// with the real analyzer: which declarations nothing in the project
/// refers to.
library;

import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('unused_code, in an application marked publish_to: none,', () {
    late Set<String> unused;
    late Map<String, Object?> result;

    setUpAll(() async {
      result = await _crossFile(_application);
      unused = _unusedIn(result);
    });

    test('reports an unused public class and an unused member of a used '
        'class', () {
      expect(
        unused,
        containsAll(['class `UnusedWidget`', 'method `Cart.unusedMember`']),
      );
    });

    test('finds an unused private function, and leaves it to the warning '
        'unused_element of the SDK that runs, which reports it', () async {
      expect(
        await _foundBesideNoSdk(_application),
        containsAll([...unused, 'function `_unusedHelper`']),
      );
      expect(unused, isNot(contains('function `_unusedHelper`')));
    });

    test('covers every kind of declaration it names on its page', () {
      expect(
        unused,
        containsAll([
          'variable `unusedSetting`',
          'getter `unusedGetter`',
          'mixin `UnusedMixin`',
          'enum `UnusedEnum`',
          'extension `UnusedExtension`',
          'extension type `UnusedId`',
          'type alias `UnusedCallback`',
          'field `Cart.unusedField`',
          'getter `Cart.unusedTotal`',
          'constructor `Cart.unusedNamed`',
          'enum value `Colour.blue`',
        ]),
      );
    });

    test('reports a function that refers only to itself', () {
      expect(unused, contains('function `countdown`'));
    });

    test('reports nothing else', () {
      expect(unused, {
        'class `UnusedWidget`',
        'method `Cart.unusedMember`',
        'variable `unusedSetting`',
        'getter `unusedGetter`',
        'mixin `UnusedMixin`',
        'enum `UnusedEnum`',
        'extension `UnusedExtension`',
        'extension type `UnusedId`',
        'type alias `UnusedCallback`',
        'field `Cart.unusedField`',
        'getter `Cart.unusedTotal`',
        'constructor `Cart.unusedNamed`',
        'enum value `Colour.blue`',
        'function `countdown`',
      });
    });

    test('reports no member of a type it reports itself', () {
      expect(unused, isNot(contains('method `UnusedWidget.build`')));
    });

    test('leaves out a constructor named _ without parameters, which keeps '
        'a class from being made', () {
      expect(unused, isNot(contains('constructor `Constants._`')));
    });

    test('takes main for an entry point', () {
      expect(unused, isNot(contains('function `main`')));
    });

    test("leaves out a declaration that @pragma('vm:entry-point') keeps, and "
        'one that an annotation of code generation keeps, with its '
        'members', () {
      expect(unused, isNot(contains('function `backgroundCallback`')));
      expect(unused, isNot(contains('class `Generated`')));
      expect(unused, isNot(contains('field `Generated.value`')));
    });

    test('leaves out an override, the member it overrides, and a member '
        'that a type inherits in place of one of an interface', () {
      expect(unused, isNot(contains('method `Base.hook`')));
      expect(unused, isNot(contains('method `Impl.hook`')));
      expect(unused, isNot(contains('method `Loud.speak`')));
      expect(unused, isNot(contains('method `Impl.toString`')));
    });

    test('counts a use from a test and a use from generated code', () {
      expect(unused, isNot(contains('function `onlyTested`')));
      expect(unused, isNot(contains('function `_fromGenerated`')));
    });

    test('counts a use of a member on a value of the type dynamic as a use '
        'of every member of that name', () {
      expect(unused, isNot(contains('method `Duck.quack`')));
    });

    test('leaves out the values of an enum used as a whole, through its '
        'values or a switch over its type', () {
      expect(unused, isNot(contains('enum value `Size.large`')));
      expect(unused, isNot(contains('enum value `Mode.b`')));
    });

    test('reports nothing in a file that unused_files reports, that does '
        'not compile, that an excluded path covers, or that only the '
        'condition of an import names', () {
      expect(
        jsonObjects(result['violations'])
            .where((violation) => violation['rule'] == 'unused_code')
            .map((violation) => violation['file'])
            .toSet(),
        {'lib/app.dart'},
      );
    });

    test('gives each result the source cross_file, the advisory tier, the '
        "declaration's name as its place, a message that names it, how to "
        "fix it and a fingerprint of the declaration's line", () {
      final violation = jsonObjects(result['violations']).firstWhere(
        (violation) =>
            violation['rule'] == 'unused_code' &&
            jsonText(violation['message']).contains('`UnusedWidget`'),
      );
      final fingerprint = fingerprintsOf([
        (
          rule: 'unused_code',
          file: 'lib/app.dart',
          line: 'class UnusedWidget {',
        ),
      ]).single;

      expect(violation, {
        'rule': 'unused_code',
        'source': 'cross_file',
        'tier': 'advisory',
        'file': 'lib/app.dart',
        'range': {
          'startLine': 5,
          'startColumn': 7,
          'endLine': 5,
          'endColumn': 19,
        },
        'message': 'Nothing in the project refers to the class `UnusedWidget`.',
        'howToFix': 'Delete the declaration if nothing needs it.',
        'fingerprint': fingerprint.published,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      });
    });
  });

  group('unused_code, in a publishable package,', () {
    test('leaves out what its public libraries export and the public '
        'members of its public types, and reports the rest but a private '
        'member, which the warning unused_element reports', () async {
      final unused = _unusedIn(await _crossFile(_package('')));

      expect(unused, {'class `NotShared`', 'function `unexported`'});
      expect(
        await _foundBesideNoSdk(_package('')),
        containsAll([...unused, 'method `Exported._unusedPrivate`']),
      );
    });

    test('leaves out what a library of lib/src exports of other libraries, '
        'for another package can import it all the same', () async {
      final unused = _unusedIn(await _crossFile(_package('')));

      expect(unused, isNot(contains('class `SharedHelper`')));
    });

    test('judges a project that is one member of a pub workspace whose '
        'root is above it as a package with a public API, for the other '
        'members use it', () async {
      final unused = _unusedIn(
        await _crossFile(_package('publish_to: none\nresolution: workspace\n')),
      );

      expect(unused, {'class `NotShared`', 'function `unexported`'});
    });

    test('counts a package with no publish_to line as publishable, and '
        'judges the same package marked publish_to: none as an '
        'application', () async {
      final application = _unusedIn(
        await _crossFile(_package('publish_to: none\n')),
      );

      expect(application, {
        'class `NotShared`',
        'class `Exported`',
        'method `Hidden.publicMember`',
        'function `exportedFunction`',
        'function `unexported`',
      });
    });

    test('reports nothing in a package whose pubspec is not valid YAML, as '
        'one being edited may be for a moment, nor in one whose pubspec '
        'names no package, and judges the packages beside it', () async {
      final broken = _unusedIn(
        await _crossFile(_package('publish_to: none\ndev_dependencies: [\n')),
      );
      Future<Set<String>> withTool(String pubspec) async => _unusedIn(
        await _crossFile({
          ..._package('publish_to: none\n'),
          'tool/pubspec.yaml': pubspec,
          'tool/bin/tool.dart': 'void main() {}\n\nint unusedTool() => 1;\n',
        }),
      );

      expect(broken, isEmpty);
      expect(
        await withTool('name: tool\npublish_to: none\n'),
        contains('function `unusedTool`'),
      );
      expect(await withTool('publish_to: none\n'), {
        'class `NotShared`',
        'class `Exported`',
        'method `Hidden.publicMember`',
        'function `exportedFunction`',
        'function `unexported`',
      });
    });
  });
}

/// An application marked `publish_to: none`, with a declaration of each
/// kind the check tells apart.
final Map<String, String> _application = {
  'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
  'analysis_options.yaml': _options,
  'lib/main.dart': '''
import 'app.dart';
import 'legacy/old.dart';
import 'platform/io.dart' if (dart.library.js_interop) 'platform/web.dart';

void main() => run(oldMarker + platformCode());
''',
  'lib/platform/io.dart': 'int platformCode() => 1;\n',
  'lib/platform/web.dart': 'int platformCode() => 2;\n',
  'lib/app.dart': '''
import 'annotations.dart';

part 'app.g.dart';

class UnusedWidget {
  int build() => 1;
}

int _unusedHelper() => 1;

final unusedSetting = 1;

int get unusedGetter => 1;

mixin UnusedMixin {}

enum UnusedEnum { only }

extension UnusedExtension on int {
  int get twice => this * 2;
}

extension type UnusedId(int id) {}

typedef UnusedCallback = void Function();

int countdown(int n) => n == 0 ? 0 : countdown(n - 1);

class Cart {
  Cart(this.items);

  Cart.unusedNamed() : items = 0;

  final int items;

  int unusedField = 0;

  int get unusedTotal => items;

  int total() => items;

  int unusedMember() => 2;
}

enum Colour { red, blue }

class Constants {
  Constants._();

  static const answer = 42;
}

enum Size { small, large }

enum Mode { a, b }

class Base {
  void hook() {}
}

class Impl extends Base {
  @override
  void hook() {}

  @override
  String toString() => 'Impl';
}

abstract interface class Speaker {
  void speak();
}

class Loud {
  void speak() {}
}

class Both extends Loud implements Speaker {}

class Duck {
  void quack() {}
}

@pragma('vm:entry-point')
void backgroundCallback() {}

@generate
class Generated {
  int value = 0;
}

int _fromGenerated() => 1;

void run(int marker) {
  final cart = Cart(1);
  final Speaker speaker = Both();
  speaker.speak();
  final Object duck = Duck();
  final dynamic anything = duck;
  anything.quack();
  print([marker, cart.total(), Colour.red, Size.values, Impl()]);
  print(Constants.answer);
  print(generatedValue);
  print(switch (Mode.a) {
    Mode.a => 1,
    _ => 2,
  });
}
''',
  'lib/app.g.dart': '''
part of 'app.dart';

final generatedValue = _fromGenerated();

int _unusedInGenerated() => 1;
''',
  'lib/annotations.dart': '''
import 'app.dart';

const generate = Object();

Base base() => Base();
''',
  'lib/only_tested.dart': 'int onlyTested() => 1;\n',
  'lib/unreached.dart': 'int unreached() => 1;\n',
  'lib/broken.dart': "int broken() => 'not a number';\n",
  'lib/legacy/old.dart': '''
const oldMarker = 1;

int old() => 1;
''',
  'test/only_tested_test.dart': '''
import 'package:temporary_project/annotations.dart';
import 'package:temporary_project/only_tested.dart';

void main() => print([onlyTested(), base()]);
''',
};

/// The options of [_application]: the development variant of `strict`,
/// with a path that the check excludes.
final _options =
    '''
include: ${developmentVariantAddress('strict')}

assay:
  cross_file:
    unused_code:
      exclude: ["lib/legacy/**"]
''';

/// A package with a public library that exports a class and a function of
/// `lib/src`, and a function there that it does not export, and a program
/// that imports the library; [publishTo] is its `publish_to` line, or
/// empty.
Map<String, String> _package(String publishTo) => {
  'pubspec.yaml': 'name: temporary_project\n$publishTo',
  'bin/main.dart': '''
import 'package:temporary_project/temporary_project.dart';

void main() {}
''',
  'lib/temporary_project.dart': '''
export 'src/api.dart' show Exported, exportedFunction;
''',
  'lib/src/api.dart': '''
import 'protected.dart';

class Exported {
  void publicMember() {}

  void _unusedPrivate() {}
}

class Hidden {
  void publicMember() {}
}

int exportedFunction() => Hidden().hashCode + SharedHelper().hashCode;

int unexported() => 1;
''',
  'lib/src/protected.dart': '''
export 'shared_with_packages.dart' show SharedHelper;
''',
  'lib/src/shared_with_packages.dart': '''
class SharedHelper {}

class NotShared {}
''',
};

/// The JSON result of `cross-file unused_code` in a project made of
/// [files]; with the development variant of `strict` as its options unless
/// they hold some.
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
    'unused_code',
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect(exitCode, 0, reason: '$err');
  return jsonObject(jsonDecode('$out'));
}

/// What `unused_code` finds in a project made of [files], judged as
/// [_crossFile] judges it but beside no SDK, so that it leaves no result to
/// a warning of the analyzer; each as the kind and the name that its
/// message gives.
Future<Set<String>> _foundBesideNoSdk(Map<String, String> files) async {
  final project = Project(
    await temporaryProject({
      'analysis_options.yaml':
          'include: ${developmentVariantAddress('strict')}\n',
      ...files,
    }),
  );
  try {
    final result = await CrossFileChecks(Engine(rules: ruleRegistry, sdk: null))
        .run(
          project,
          project.readConfiguration(ruleRegistry),
          only: {'unused_code'},
        );
    return {
      for (final violation in result.violations)
        violation.message
            .replaceFirst('Nothing in the project refers to the ', '')
            .replaceAll(RegExp(r'\.$'), ''),
    };
  } finally {
    await project.dispose();
  }
}

/// What `unused_code` reports in [result], each as the kind and the name
/// that its message gives.
Set<String> _unusedIn(Map<String, Object?> result) => {
  for (final violation in jsonObjects(result['violations']))
    if (violation['rule'] == 'unused_code')
      jsonText(violation['message'])
          .replaceFirst('Nothing in the project refers to the ', '')
          .replaceAll(RegExp(r'\.$'), ''),
};
