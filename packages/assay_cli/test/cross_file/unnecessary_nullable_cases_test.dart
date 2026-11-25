/// The three cases of the cross-file check `unnecessary_nullable` beside a
/// nullable parameter to which every call passes a value: a parameter that
/// every call passes null, an optional parameter that no call passes, and a
/// return type written nullable that gives no null. On small projects on
/// disk, judged with the real analyzer.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('unnecessary_nullable, in an application marked publish_to: none,', () {
    late List<Map<String, Object?>> violations;
    late Set<String> messages;

    setUpAll(() async {
      violations = await _violationsIn(_application);
      messages = {
        for (final violation in violations) jsonText(violation['message']),
      };
    });

    /// The how-to-fix text of the result whose message is [message].
    String howToFixOf(String message) => jsonText(
      violations.firstWhere(
        (violation) => violation['message'] == message,
      )['howToFix'],
    );

    test('reports a parameter to which every call passes null, also where '
        'a call leaves it out with no default, with how to fix it', () {
      const message =
          'The parameter `reason` of the function `stop` is always null: '
          'every call in the project passes it null.';

      expect(
        messages,
        containsAll([
          message,
          'The parameter `filter` of the method `Store.find` is always '
              'null: every call in the project passes it null.',
        ]),
      );
      expect(
        howToFixOf(message),
        'Remove the parameter and the code for a value of it, unless a '
        'caller is meant to pass one.',
      );
    });

    test('reports an optional parameter that no call passes, positional or '
        'named, with a how-to-fix text that tells a default from none', () {
      const withDefault =
          'The optional parameter `step` of the function `advance` is never '
          'passed: every call in the project leaves it out.';
      const withoutDefault =
          'The optional parameter `note` of the constructor `Store` is never '
          'passed: every call in the project leaves it out.';

      expect(
        messages,
        containsAll([
          withDefault,
          withoutDefault,
          'The optional parameter `extra` of the function `sum` is never '
              'passed: every call in the project leaves it out.',
        ]),
      );
      expect(
        howToFixOf(withDefault),
        'Remove the parameter and use its default value where it is read, '
        'unless a caller is meant to pass it.',
      );
      expect(
        howToFixOf(withoutDefault),
        'Remove the parameter, which is always null, and the code for a '
        'value of it, unless a caller is meant to pass it.',
      );
    });

    test('reports a return type written nullable from which no way out gives '
        'null, of a private function too and of an async one, at the return '
        'type, with how to fix it', () {
      expect(
        messages,
        containsAll([
          'The return type of the function `title` is nullable, but no way '
              'out of it gives null.',
          'The return type of the function `_count` is nullable, but no way '
              'out of it gives null.',
          'The return type of the method `Store.load` is nullable, but no '
              'way out of it gives null.',
          'The return type of the function `pick` is nullable, but no way '
              'out of it gives null.',
        ]),
      );
      final title = violations.firstWhere(
        (violation) => jsonText(violation['message']).contains('`title`'),
      );
      expect(title['range'], {
        'startLine': 3,
        'startColumn': 1,
        'endLine': 3,
        'endColumn': 8,
      });
      expect(
        title['howToFix'],
        'Make the return type non-nullable if no '
        'caller needs to test for null.',
      );
      expect(title['tier'], 'advisory');
    });

    test('reports nothing else, beside one parameter to which every call '
        'passes a value', () {
      expect(messages, hasLength(10));
      expect(
        messages,
        contains(
          'The parameter `value` of the function `passOn` is nullable, but '
          'every call in the project passes it a value that cannot be null.',
        ),
      );
    });

    test('leaves out a parameter to which a call passes a value, one that '
        'a call leaves out with a default, a super parameter and a key of a '
        'widget, the parameters of copyWith and those of a generated '
        'file', () {
      for (final name in [
        '`mode` of the function `stop`',
        '`limit` of the method `Store.find`',
        '`size` of the constructor `Child`',
        '`key` of the constructor `Tile`',
        '`key` of the constructor `OldTile`',
        '`label` of the method `Store.copyWith`',
        '`children` of the constructor `PageRoute`',
      ]) {
        expect(messages.where((message) => message.contains(name)), isEmpty);
      }
    });

    test('leaves out a return type of which a way out gives null or may: a '
        'null, a value that may be null, the end '
        'of a block, a switch; and a function torn off, an override and '
        'what it overrides', () {
      for (final name in [
        '`maybeTitle`',
        '`nothing`',
        '`passOn`',
        '`fallsThrough`',
        '`bySwitch`',
        '`tornOff`',
        '`Base.make`',
        '`Impl.make`',
        '`neverCalled`',
      ]) {
        expect(
          messages.where(
            (message) =>
                message.startsWith('The return type of the ') &&
                message.contains(name),
          ),
          isEmpty,
        );
      }
    });
  });

  group('unnecessary_nullable, in a package,', () {
    test('leaves out what a publishable package exports, in every case, and '
        'reports what it does not', () async {
      final violations = await _violationsIn(_package);

      expect(
        {for (final violation in violations) jsonText(violation['message'])},
        {
          'The optional parameter `value` of the function `unexported` is '
              'never passed: every call in the project leaves it out.',
          'The return type of the function `unexportedName` is nullable, '
              'but no way out of it gives null.',
        },
      );
    });
  });
}

/// An application marked `publish_to: none`, with a declaration of each
/// kind the three cases tell apart.
final Map<String, String> _application = {
  'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
  'lib/app.dart': r'''
import 'package:flutter/widgets.dart';

String? title(int id) => 'Item $id';

String? maybeTitle(int id) => id > 0 ? 'Item $id' : null;

int? _count(List<int> values) {
  if (values.isEmpty) return 0;
  return values.length;
}

void stop({String? reason, int? mode}) {}

void advance({int step = 1}) {}

int sum(int a, [int? extra]) => a + (extra ?? 0);

String? nothing(bool ready) {
  if (ready) return null;
  return 'x';
}

String? passOn(String? value) => value;

String? fallsThrough(bool ready) {
  if (ready) return 'yes';
}

String? bySwitch(int value) {
  switch (value) {
    case 0:
      return 'zero';
    default:
      return 'other';
  }
}

String? tornOff(int value) => '$value';

String? neverCalled() => 'x';

Future<String?> pick() async => 'picked';

class Store {
  Store({this.label, this.note});

  final String? label;

  final String? note;

  int find(int id, [int? filter, int limit = 10]) => id + (filter ?? limit);

  Future<int?> load() async {
    try {
      return 1;
    } on FormatException {
      return 2;
    }
  }

  Store copyWith({String? label}) => Store(label: label ?? this.label);
}

class Base {
  String? make() => 'base';
}

class Impl extends Base {
  @override
  String? make() => 'impl';
}

class Parent {
  Parent({int? size}) : size = size ?? 0;

  final int size;
}

class Child extends Parent {
  Child({super.size});
}

class Tile extends StatelessWidget {
  const Tile({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class OldTile extends StatelessWidget {
  const OldTile({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) => const SizedBox();
}

Future<void> run() async {
  print([title(1), maybeTitle(1), _count([1]), sum(1), sum(2)]);
  stop(reason: null, mode: 1);
  stop();
  advance();
  print([nothing(true), passOn('a'), fallsThrough(true), bySwitch(1)]);
  print([1].map(tornOff));
  print([await pick()]);
  final store = Store();
  print([store.find(1, null, 3), store.find(2), await store.load()]);
  print(store.copyWith().label);
  final Base base = Impl();
  print([base.make(), Child().size, const Tile(), const OldTile()]);
}
''',
  'lib/routes.gr.dart': '''
// GENERATED CODE - DO NOT MODIFY BY HAND

class PageRoute {
  const PageRoute({List<Object>? children});
}
''',
  'lib/main.dart': '''
import 'app.dart';
import 'routes.gr.dart';

Future<void> main() async {
  print(const PageRoute());
  await run();
}
''',
};

/// A package whose public library exports a function and leaves out
/// another, each with an optional parameter that no call passes and a
/// return type that gives no null, and a program that calls them.
final Map<String, String> _package = {
  'pubspec.yaml': 'name: temporary_project\n',
  'bin/main.dart': '''
import 'package:temporary_project/src/api.dart';

void main() => print([
  exported(),
  unexported(),
  exportedName(),
  unexportedName(),
]);
''',
  'lib/temporary_project.dart': '''
export 'src/api.dart' show exported, exportedName;
''',
  'lib/src/api.dart': '''
int exported({int? value}) => value ?? 0;

int unexported({int? value}) => value ?? 0;

String? exportedName() => 'a';

String? unexportedName() => 'b';
''',
};

/// The violations of `cross-file unnecessary_nullable`, as JSON, in a
/// project made of [files] with the stand-in Flutter among its packages
/// and the development variant of `strict` as its options.
Future<List<Map<String, Object?>>> _violationsIn(
  Map<String, String> files,
) async {
  final project = await temporaryProject({
    'analysis_options.yaml':
        'include: ${developmentVariantAddress('strict')}\n',
    '.dart_tool/package_config.json': jsonEncode({
      'configVersion': 2,
      'packages': [
        for (final (package, root) in [
          ('assay_lints', presetPackageRoot()),
          (
            'flutter',
            p.join(
              packageRoot(),
              'test',
              'fixtures',
              'stand_in_packages',
              'flutter',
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
          'name': 'temporary_project',
          'rootUri': '../',
          'packageUri': 'lib/',
          'languageVersion': '3.11',
        },
      ],
    }),
    ...files,
  });
  final out = StringBuffer();
  final err = StringBuffer();
  final exitCode = await runAssay([
    'cross-file',
    'unnecessary_nullable',
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect(exitCode, 0, reason: '$err');
  return [
    for (final violation in jsonObjects(
      jsonObject(jsonDecode('$out'))['violations'],
    ))
      if (violation['rule'] == 'unnecessary_nullable') violation,
  ];
}
