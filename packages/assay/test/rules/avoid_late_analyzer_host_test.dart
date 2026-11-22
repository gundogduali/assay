import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `avoid_late`. They state the same places as the
/// own-harness tests in `avoid_late_test.dart`; the two files are kept in
/// step.
void main() {
  const rule = AvoidLate();

  /// The range of [name], the name of a variable, which starts at
  /// [line]:[column].
  ViolationRange at(int line, int column, String name) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + name.length,
  );

  /// Asserts that the rule reports [source] at exactly [places], under the
  /// rule parameters [parameters] over its defaults.
  Future<void> expectViolations(
    String source,
    List<ViolationRange> places, {
    Map<String, Object?> parameters = const {},
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations(source, places),
    parameters: SetRuleParameters(values: parameters),
  );

  group('avoid_late reports in the analyzer host', () {
    test('a late field with no initializer, at its name, at info severity, '
        'with the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
class Session {
  late String token;
}
''',
          [at(2, 15, 'token')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a late top-level variable, a late static field and a late local '
        'variable', () async {
      await expectViolations(
        '''
late int counter;

class Registry {
  static late Registry instance;
}

int twice(int value) {
  late int result;
  result = value * 2;
  return result;
}
''',
        [at(1, 10, 'counter'), at(4, 24, 'instance'), at(8, 12, 'result')],
      );
    });

    test('a late final variable with no initializer', () async {
      await expectViolations(
        '''
late final int limit;

class Page {
  late final String title;
}
''',
        [at(1, 16, 'limit'), at(4, 21, 'title')],
      );
    });

    test('each variable of one declaration that has no initializer', () async {
      await expectViolations(
        '''
late int first, second = 2, third;
''',
        [at(1, 10, 'first'), at(1, 29, 'third')],
      );
    });

    test('a late variable that is declared with var or with no type', () async {
      await expectViolations(
        '''
late var pending;

class Cache {
  late final entries;
}
''',
        [at(1, 10, 'pending'), at(4, 14, 'entries')],
      );
    });

    test('a late final variable when allow_final is false', () async {
      await expectViolations(
        '''
late final int limit;

class Page {
  late final String title;
}
''',
        [at(1, 16, 'limit'), at(4, 21, 'title')],
        parameters: {'allow_final': false},
      );
    });

    test(
      'a late variable that is not final when allow_final is true',
      () async {
        await expectViolations(
          '''
late int counter;

late final int limit;
''',
          [at(1, 10, 'counter')],
          parameters: {'allow_final': true},
        );
      },
    );
  });

  group('avoid_late does not report in the analyzer host', () {
    test('a late variable with an initializer', () async {
      await expectViolations('''
late final int limit = compute();

late int counter = 0;

class Page {
  late final String title = 'Home';

  static late final Page home = Page();
}

int compute() {
  late final value = 21 * 2;
  return value;
}
''', const []);
    });

    test('a variable with no initializer that is not late', () async {
      await expectViolations('''
int? counter;

class Page {
  Page(this.title);

  final String title;

  String? subtitle;

  static Page? home;
}

int twice(int value) {
  int result;
  result = value * 2;
  return result;
}
''', const []);
    });

    test('a late final variable with no initializer when allow_final is '
        'true', () async {
      await expectViolations(
        '''
late final int limit;

class Page {
  late final String title;

  static late final Page home;
}

int compute() {
  late final int value;
  value = 42;
  return value;
}
''',
        const [],
        parameters: {'allow_final': true},
      );
    });

    test('the word in a name, a string or a comment', () async {
      await expectViolations('''
// A late variable is checked at run time.

/// Whether the delivery is late.
const lateLabel = 'late';

bool isLate(String late) => late == lateLabel;
''', const []);
    });
  });
}
