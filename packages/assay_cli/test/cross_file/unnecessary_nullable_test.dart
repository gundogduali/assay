/// The cross-file check `unnecessary_nullable` on small projects on disk,
/// judged with the real analyzer: which parameters are declared nullable
/// while every call in the project passes a value that cannot be null.
library;

import 'dart:convert';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/json_values.dart';
import '../support/temporary_project.dart';

void main() {
  group('unnecessary_nullable, in an application marked publish_to: none,', () {
    late Set<String> reported;
    late Map<String, Object?> result;

    setUpAll(() async {
      result = await _crossFile(_application);
      reported = _reportedIn(result);
    });

    test('reports a positional and a named parameter to which every call '
        'passes a value that cannot be null', () {
      expect(
        reported,
        containsAll([
          '`factor` of the function `scale`',
          '`name` of the function `greet`',
        ]),
      );
    });

    test('reports the parameters of a method and of constructors, with and '
        'without a name', () {
      expect(
        reported,
        containsAll([
          '`count` of the method `Cart.add`',
          '`items` of the constructor `Cart`',
          '`size` of the constructor `Cart.sized`',
        ]),
      );
    });

    test('counts a call from a test as a call', () {
      expect(reported, contains('`value` of the function `onlyTestCalls`'));
    });

    test('reports an optional parameter that a call leaves out, where its '
        'default value cannot be null', () {
      expect(reported, contains('`value` of the function `withDefault`'));
    });

    test('reports nothing else', () {
      expect(reported, {
        '`factor` of the function `scale`',
        '`name` of the function `greet`',
        '`count` of the method `Cart.add`',
        '`items` of the constructor `Cart`',
        '`size` of the constructor `Cart.sized`',
        '`value` of the function `onlyTestCalls`',
        '`value` of the function `withDefault`',
      });
    });

    test('leaves out a parameter to which a call passes null, or a value '
        'that may be null', () {
      expect(reported, isNot(contains('`value` of the function `withNull`')));
      expect(
        reported,
        isNot(contains('`value` of the function `withNullable`')),
      );
    });

    test('leaves out an optional parameter with no default that a call '
        'leaves out', () {
      expect(reported, isNot(contains('`value` of the function `leftOut`')));
    });

    test('leaves out a function with no call, and one used as a value', () {
      expect(
        reported,
        isNot(contains('`value` of the function `neverCalled`')),
      );
      expect(reported, isNot(contains('`value` of the function `tornOff`')));
      expect(reported, isNot(contains('`value` of the method `Cart.handOn`')));
    });

    test('leaves out an override and the member it overrides', () {
      expect(reported, isNot(contains('`value` of the method `Base.hook`')));
      expect(reported, isNot(contains('`value` of the method `Impl.hook`')));
    });

    test('leaves out the parameters of a method named copyWith, which a '
        'call leaves out to keep a value as it is', () {
      expect(
        reported,
        isNot(contains('`total` of the method `Cart.copyWith`')),
      );
    });

    test('leaves out a declaration that an annotation keeps alive, and one '
        'whose name is called on a value of the type dynamic', () {
      expect(
        reported,
        isNot(contains('`value` of the function `backgroundCallback`')),
      );
      expect(
        reported,
        isNot(contains('`value` of the method `Generated.fill`')),
      );
      expect(reported, isNot(contains('`value` of the method `Duck.quack`')));
    });

    test('leaves out the parameter of a constructor that a super parameter '
        'passes on with its own nullable type', () {
      expect(reported, isNot(contains('`size` of the constructor `Parent`')));
    });

    test('gives each result the source cross_file, the advisory tier, the '
        "parameter's name as its place, a message that names it and its "
        "function, how to fix it and a fingerprint of the parameter's "
        'line', () {
      final violation = jsonObjects(result['violations']).firstWhere(
        (violation) => jsonText(violation['message']).contains('`scale`'),
      );
      final fingerprint = fingerprintsOf([
        (
          rule: 'unnecessary_nullable',
          file: 'lib/app.dart',
          line: 'int scale(int? factor) => (factor ?? 1) * 2;',
        ),
      ]).single;

      expect(violation, {
        'rule': 'unnecessary_nullable',
        'source': 'cross_file',
        'tier': 'advisory',
        'file': 'lib/app.dart',
        'range': {
          'startLine': 3,
          'startColumn': 16,
          'endLine': 3,
          'endColumn': 22,
        },
        'message':
            'The parameter `factor` of the function `scale` is nullable, but '
            'every call in the project passes it a value that cannot be '
            'null.',
        'howToFix':
            'Make the parameter non-nullable if no caller needs to pass null.',
        'fingerprint': fingerprint.published,
        'baseline': null,
        'inBaseline': false,
        'fixAvailable': false,
      });
    });
    test('tells to make an optional parameter that every call passes '
        'required as well, and not one whose default value cannot be '
        'null', () {
      String howToFixAt(String function) => jsonText(
        jsonObjects(result['violations']).firstWhere(
          (violation) => jsonText(violation['message']).contains('`$function`'),
        )['howToFix'],
      );

      expect(
        howToFixAt('greet'),
        'Make the parameter required and non-nullable if no caller needs to '
        'pass null.',
      );
      expect(
        howToFixAt('withDefault'),
        'Make the parameter non-nullable if no caller needs to pass null.',
      );
    });
  });

  group('unnecessary_nullable, in a package,', () {
    test('leaves out what a publishable package exports, and reports the '
        'rest', () async {
      final reported = _reportedIn(await _crossFile(_package('')));

      expect(reported, {'`value` of the function `unexported`'});
    });

    test('reports the same declarations in a package marked publish_to: '
        'none', () async {
      final reported = _reportedIn(
        await _crossFile(_package('publish_to: none\n')),
      );

      expect(reported, {
        '`value` of the function `exportedFunction`',
        '`value` of the method `Exported.member`',
        '`value` of the function `unexported`',
      });
    });
  });
}

/// An application marked `publish_to: none`, with a parameter of each kind
/// the check tells apart.
final Map<String, String> _application = {
  'pubspec.yaml': 'name: temporary_project\npublish_to: none\n',
  'lib/app.dart': '''
import 'annotations.dart';

int scale(int? factor) => (factor ?? 1) * 2;

String greet({String? name}) => name ?? '';

int withNull(int? value) => value ?? 0;

int withNullable(int? value) => value ?? 0;

int leftOut([int? value]) => value ?? 0;

int withDefault({int? value = 3}) => value ?? 0;

int tornOff(int? value) => value ?? 0;

int neverCalled(int? value) => value ?? 0;

int onlyTestCalls(int? value) => value ?? 0;

class Cart {
  Cart(int? items) : total = items ?? 0;

  Cart.sized({int? size}) : total = size ?? 0;

  final int total;

  int add(int? count) => total + (count ?? 0);

  int handOn(int? value) => value ?? 0;

  Cart copyWith({int? total}) => Cart(total ?? this.total);
}

class Base {
  void hook(int? value) {}
}

class Impl extends Base {
  @override
  void hook(int? value) {}
}

class Duck {
  void quack(int? value) {}
}

class Parent {
  Parent({int? size}) : size = size ?? 0;

  final int size;
}

class Child extends Parent {
  Child({super.size});
}

@pragma('vm:entry-point')
void backgroundCallback(int? value) {}

@generate
class Generated {
  void fill(int? value) {}
}

void run(int? maybe) {
  print([scale(2), greet(name: 'a'), withNull(null), withNull(1)]);
  print([withNullable(maybe), withNullable(1), leftOut(), leftOut(1)]);
  print([withDefault(), withDefault(value: 2), Cart(1).add(2)]);
  print([Cart.sized(size: 3), [1].map(tornOff), tornOff(1)]);
  final cart = Cart(2);
  print([cart.handOn(1), [1].map(cart.handOn), cart.copyWith(total: 3)]);
  final Base base = Impl();
  base.hook(1);
  Impl().hook(2);
  Duck().quack(1);
  final dynamic duck = Duck();
  duck.quack(null);
  backgroundCallback(1);
  Generated().fill(1);
  print(Child(size: 1).size);
}
''',
  'lib/annotations.dart': 'const generate = Object();\n',
  'lib/main.dart': '''
import 'app.dart';

void main() => run(null);
''',
  'test/app_test.dart': '''
import 'package:temporary_project/app.dart';

void main() => print(onlyTestCalls(1));
''',
};

/// A package with a public library that exports a function and a class of
/// `lib/src`, and a function there that it does not export, each with a
/// nullable parameter, and a program that calls them; [publishTo] is its
/// `publish_to` line, or empty.
Map<String, String> _package(String publishTo) => {
  'pubspec.yaml': 'name: temporary_project\n$publishTo',
  'bin/main.dart': '''
import 'package:temporary_project/src/api.dart';

void main() => print([exportedFunction(1), Exported().member(2), unexported(3)]);
''',
  'lib/temporary_project.dart': '''
export 'src/api.dart' show Exported, exportedFunction;
''',
  'lib/src/api.dart': '''
class Exported {
  int member(int? value) => value ?? 0;
}

int exportedFunction(int? value) => value ?? 0;

int unexported(int? value) => value ?? 0;
''',
};

/// The JSON result of `cross-file unnecessary_nullable` in a project made
/// of [files], with the development variant of `strict` as its options.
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
    'unnecessary_nullable',
    '--reporter',
    'json',
  ], CommandEnvironment(workingDirectory: project, out: out, err: err));
  expect(exitCode, 0, reason: '$err');
  return jsonObject(jsonDecode('$out'));
}

/// What `unnecessary_nullable` reports in [result] of a parameter to which
/// every call passes a value that cannot be null, each as the parameter and
/// the function that its message names. The results of its other cases are
/// left out: `unnecessary_nullable_cases_test.dart` tests them.
Set<String> _reportedIn(Map<String, Object?> result) => {
  for (final violation in jsonObjects(result['violations']))
    if (violation['rule'] == 'unnecessary_nullable')
      if (jsonText(violation['message']) case final message
          when message.endsWith(_firstCase))
        message.replaceFirst('The parameter ', '').replaceFirst(_firstCase, ''),
};

/// How the message of a parameter to which every call passes a value that
/// cannot be null ends.
const _firstCase =
    ' is nullable, but every call in the project passes it a value that '
    'cannot be null.';
