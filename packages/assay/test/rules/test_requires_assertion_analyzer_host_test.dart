import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `test_requires_assertion`. They state the same
/// places as the own-harness tests in `test_requires_assertion_test.dart`;
/// the two files are kept in step.
void main() {
  const rule = TestRequiresAssertion();

  /// A minimal stand-in for the functions of a test package. It is added
  /// after the source of each test, so the lines of the source keep their
  /// numbers.
  const testApi = '''

void group(String description, void Function() body) {}
void test(String description, Object? Function() body) {}
void testWidgets(String description, Object? Function(Object tester) body) {}
void expect(Object? actual, Object? matcher) {}
Never fail(String message) => throw message;
''';

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source], a test file that has the
  /// stand-in for the test package below it, at exactly [places], under the
  /// rule parameters [parameters] over its defaults.
  Future<void> expectViolations(
    String source,
    List<ViolationRange> places, {
    Map<String, Object?> parameters = const {},
  }) => inAnalyzerHost(
    rule,
    (host) => host.assertViolations('$source$testApi', places),
    parameters: SetRuleParameters(values: parameters),
  );

  group('test_requires_assertion reports in the analyzer host', () {
    test('a test whose body makes no assertion, at the name of the test '
        'function, with the message and the how-to-fix text of the '
        'rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void main() {
  test('adds two numbers', () {
    final sum = 1 + 2;
    print(sum);
  });
}
$testApi''',
          [at(2, 3, 'test')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a test whose body is empty', () async {
      await expectViolations(
        '''
void main() {
  test('does nothing', () {});
  test('returns nothing', () => null);
  test('says what is missing', () {
    // The assertion comes later.
  });
}
''',
        [at(2, 3, 'test'), at(3, 3, 'test'), at(4, 3, 'test')],
      );
    });

    test('a test in a group, an asynchronous test and a widget '
        'test', () async {
      await expectViolations(
        '''
void main() {
  group('the counter', () {
    test('loads', () async {
      await load();
    });
  });
  testWidgets('shows the page', (tester) async {
    await pump(tester);
  });
}

Future<void> load() async {}

Future<void> pump(Object tester) async {}
''',
        [at(3, 5, 'test'), at(7, 3, 'testWidgets')],
      );
    });

    test('a test that only calls a function whose own body asserts, or '
        'only mentions an assertion without calling it', () async {
      await expectViolations(
        '''
void main() {
  test('is three', () {
    checkIsThree(3);
  });
  test('keeps the assertion', () {
    final check = expect;
    print(check);
  });
}

void checkIsThree(int value) {
  expect(value, 3);
}
''',
        [at(2, 3, 'test'), at(5, 3, 'test')],
      );
    });

    test('a test whose calls hold the name of an assertion only inside a '
        'longer name that no pattern matches', () async {
      await expectViolations(
        '''
void main() {
  test('holds the words', () {
    unexpected();
    reverify();
    failFast();
  });
}

void unexpected() {}

void reverify() {}

void failFast() {}
''',
        [at(2, 3, 'test')],
      );
    });

    test('a test whose calls match a pattern only once more than the leading '
        'underscores of their names is left out', () async {
      await expectViolations(
        '''
void main() {
  test('holds the words', () {
    _unexpected();
    check_expect();
    _re_verify();
  });
}

void _unexpected() {}

void check_expect() {}

void _re_verify() {}
''',
        [at(2, 3, 'test')],
      );
    });

    test('the calls that the rule parameter test_functions names, a call of '
        'a variable too, in place of test and testWidgets', () async {
      await expectViolations(
        '''
void main() {
  scenario('opens the page', () {
    print('open');
  });
  property('holds for every number', () {
    print('holds');
  });
  test('adds two numbers', () {
    print('adds');
  });
  scenario('closes the page', () {
    expect(1, 1);
  });
}

void scenario(String description, void Function() body) {}

final void Function(String, void Function()) property = scenario;
''',
        [at(2, 3, 'scenario'), at(5, 3, 'property')],
        parameters: {
          'test_functions': ['scenario', 'property'],
        },
      );
    });

    test('a test that asserts only by a name the rule parameter '
        'assertion_patterns no longer holds', () async {
      await expectViolations(
        '''
void main() {
  test('by a prefix', () {
    checkTotal(3);
  });
  test('by a suffix', () {
    goldenMatches('page');
  });
  test('by a whole name', () {
    must(true);
  });
  test('by expect', () {
    expect(1, 1);
  });
  test('by a longer name', () {
    mustNot(false);
  });
  test('by an assert statement', () {
    assert(1 + 1 == 2);
  });
}

void checkTotal(int total) {}

void goldenMatches(String name) {}

void must(bool condition) {}

void mustNot(bool condition) {}
''',
        [at(11, 3, 'test'), at(14, 3, 'test'), at(17, 3, 'test')],
        parameters: {
          'assertion_patterns': ['check*', '*Matches', 'must'],
        },
      );
    });

    test('a test whose call lacks the underscore that a pattern of the rule '
        'parameter assertion_patterns starts with', () async {
      await expectViolations(
        '''
void main() {
  test('without the underscore', () {
    checkTotal(3);
  });
  test('with it', () {
    _checkTotal(3);
  });
}

void checkTotal(int total) {}

void _checkTotal(int total) {}
''',
        [at(2, 3, 'test')],
        parameters: {
          'assertion_patterns': ['_check*'],
        },
      );
    });

    test('every test when the rule parameter assertion_patterns is '
        'empty', () async {
      await expectViolations(
        '''
void main() {
  test('adds two numbers', () {
    expect(1 + 2, 3);
  });
}
''',
        [at(2, 3, 'test')],
        parameters: {'assertion_patterns': <String>[]},
      );
    });
  });

  group('test_requires_assertion does not report in the analyzer host', () {
    test('a test whose body calls expect', () async {
      await expectViolations('''
void main() {
  test('adds two numbers', () {
    expect(1 + 2, 3);
  });
  test('subtracts', () => expect(3 - 2, 1));
  testWidgets('shows the page', (tester) async {
    await pump(tester);
    expect(tester, tester);
  });
}

Future<void> pump(Object tester) async {}
''', const []);
    });

    test('a test whose assertion stands in a loop, in a callback or in a '
        'local function of its body', () async {
      await expectViolations('''
void main() {
  test('every value is positive', () {
    for (final value in [1, 2, 3]) {
      expect(value > 0, true);
    }
  });
  test('every listener is told', () {
    each([1, 2, 3], (value) {
      expect(value > 0, true);
    });
  });
  test('the first is one', () {
    void check(int value) {
      expect(value, 1);
    }

    check(1);
  });
}

void each(List<int> values, void Function(int value) body) {}
''', const []);
    });

    test('a test whose assertion matches a pattern through the wildcard, '
        'as a function, a method or a variable', () async {
      await expectViolations('''
void main() {
  test('later', () {
    expectLater(1, 1);
  });
  test('never called', () {
    verifyNever(1);
  });
  test('on an object', () {
    Robot().expectVisible();
  });
  test('by a variable', () {
    expectOne(1);
  });
  test('by a variable of an object', () {
    Robot().verifyTapped(1);
  });
  test('by a variable of a named object', () {
    final robot = Robot();
    robot.verifyTapped(1);
  });
}

void expectLater(Object? actual, Object? matcher) {}

void verifyNever(Object? call) {}

final void Function(int value) expectOne = (value) {};

class Robot {
  final void Function(int count) verifyTapped = (count) {};

  void expectVisible() {}
}
''', const []);
    });

    test('a test whose assertion matches a pattern once the leading '
        'underscores of its name are left out, as a function, a method or '
        'a variable', () async {
      await expectViolations('''
void main() {
  test('by a private function', () {
    _expectSilent(1);
  });
  test('by two underscores', () {
    __verifyAll();
  });
  test('by a private method', () {
    Robot()._expectVisible();
  });
  test('by a private variable', () {
    _assertEven(2);
  });
  test('by a whole name', () {
    _fail();
  });
}

void _expectSilent(int value) {}

void __verifyAll() {}

void _fail() {}

final void Function(int value) _assertEven = (value) {};

class Robot {
  void _expectVisible() {}
}
''', const []);
    });

    test('a test that calls fail, or that has an assert statement', () async {
      await expectViolations('''
void main() {
  test('is not reached', () {
    fail('This test always fails.');
  });
  test('holds', () {
    assert(1 + 1 == 2);
  });
}
''', const []);
    });

    test('a call of a test function that has no function literal among its '
        'arguments, and a method of that name on an object', () async {
      await expectViolations('''
void main() {
  test('by its name', body);
  Probe().test('a method', () {});
}

void body() {}

class Probe {
  void test(String description, void Function() body) {}
}
''', const []);
    });

    test('a function literal handed to a call that declares no '
        'test', () async {
      await expectViolations('''
void main() {
  setUp(() {});
  group('nothing yet', () {});
}

void setUp(void Function() body) {}
''', const []);
    });

    test('anything when the rule parameter test_functions is empty', () async {
      await expectViolations(
        '''
void main() {
  test('does nothing', () {});
}
''',
        const [],
        parameters: {'test_functions': <String>[]},
      );
    });
  });
}
