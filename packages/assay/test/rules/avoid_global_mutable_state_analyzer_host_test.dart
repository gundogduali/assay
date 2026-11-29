import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `avoid_global_mutable_state`. They state the
/// same places as the own-harness tests in
/// `avoid_global_mutable_state_test.dart`; the two files are kept in step.
void main() {
  const rule = AvoidGlobalMutableState();

  /// The range of [name], the name of a variable, which starts at
  /// [line]:[column].
  ViolationRange at(int line, int column, String name) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + name.length,
  );

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

  group('avoid_global_mutable_state reports in the analyzer host', () {
    test('a top-level variable that is neither final nor const, at its '
        'name, at info severity, with the message and the how-to-fix text '
        'of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int counter = 0;
''',
          [at(1, 5, 'counter')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a top-level variable declared with var, with a type, with late '
        'or with no initializer', () async {
      await expectViolations(
        '''
var total = 0;

String? lastError;

late int limit;

List<String> names = [];
''',
        [
          at(1, 5, 'total'),
          at(3, 9, 'lastError'),
          at(5, 10, 'limit'),
          at(7, 14, 'names'),
        ],
      );
    });

    test('a static field of a class, a mixin, an enum, an extension and an '
        'extension type', () async {
      await expectViolations(
        '''
class Registry {
  static int count = 0;
}

mixin Counting {
  static int calls = 0;
}

enum Mode {
  light,
  dark;

  static Mode current = light;
}

extension Parsing on String {
  static int parsed = 0;
}

extension type Id(int value) {
  static int next = 0;
}
''',
        [
          at(2, 14, 'count'),
          at(6, 14, 'calls'),
          at(13, 15, 'current'),
          at(17, 14, 'parsed'),
          at(21, 14, 'next'),
        ],
      );
    });

    test('each variable of one declaration', () async {
      await expectViolations(
        '''
int first = 1, second = 2;
''',
        [at(1, 5, 'first'), at(1, 16, 'second')],
      );
    });

    test('a static late variable', () async {
      await expectViolations(
        '''
class Registry {
  static late Registry instance;
}
''',
        [at(2, 24, 'instance')],
      );
    });

    test('an external variable that is neither final nor const', () async {
      await expectViolations(
        '''
external int nativeCounter;
''',
        [at(1, 14, 'nativeCounter')],
      );
    });
  });

  group('avoid_global_mutable_state does not report in the analyzer host', () {
    test('a top-level variable or a static field that is final or '
        'const', () async {
      await expectViolations('''
const limit = 10;

final names = <String>[];

late final int total;

class Registry {
  static const size = 1;

  static final Registry instance = Registry();

  static late final int seed;
}
''', const []);
    });

    test('a private top-level variable or static field, and a static field '
        'of a private class, mixin, enum, extension or extension type, or of '
        'an unnamed extension', () async {
      await expectViolations('''
int _counter = 0;

abstract final class AppErrorBinding {
  static bool _installed = false;

  static late AppErrorBinding _instance;

  static void install() {
    if (_installed) return;
    _installed = true;
    _counter++;
  }

  static AppErrorBinding get instance => _instance;
}

class _Cache {
  static int hits = 0;
}

mixin _Counting {
  static int calls = 0;
}

enum _Mode {
  light,
  dark;

  static _Mode current = light;
}

extension _Parsing on String {
  static int parsed = 0;
}

extension on int {
  static int seen = 0;
}

extension type _Id(int value) {
  static int next = 0;
}
''', const []);
    });

    test('an instance field and a local variable', () async {
      await expectViolations('''
class Counter {
  int count = 0;

  late int step;
}

int twice(int value) {
  var result = value;
  result *= 2;
  return result;
}
''', const []);
    });

    test('a getter, a setter, a function or a static method', () async {
      await expectViolations('''
int get now => 0;

set now(int value) {
  print(value);
}

int twice(int value) => value * 2;

class Clock {
  static int get offset => 0;

  static set offset(int value) {
    print(value);
  }

  static int read() => 0;
}
''', const []);
    });
  });
}
