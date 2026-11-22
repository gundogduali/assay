import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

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

  /// The violations of the rule in [source], a test file that has the
  /// stand-in for the test package below it.
  Future<List<ResultViolation>> violationsIn(
    String source, {
    Map<String, Object?> parameters = const {},
  }) => violationsOf(
    rule,
    '$source$testApi',
    parameters: parameters,
    placed: const Placed(path: 'test/source_test.dart'),
  );

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'test_requires_assertion',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  /// The files beside the test file of a project of several files: helpers
  /// in the test directory, the code under test, libraries outside the test
  /// directories that can see the test framework, directly and through an
  /// export, and a file of generated mocks.
  const beside = {
    'test/support/helpers.dart': '''
import 'package:flutter_test/flutter_test.dart';

void shouldBeOne(int value) => expect(value, 1);

void prepare() {}

final class Harness {
  void run() {}

  void call() {}
}

extension Pumps on WidgetTester {
  Future<void> pumpApp() async {}
}
''',
    'lib/counter.dart': '''
int increment(int value) => value + 1;

class Counter {
  int value = 0;

  void add() => value++;
}
''',
    'tool/settling.dart': '''
import 'package:flutter_test/flutter_test.dart';

void settles(WidgetTester tester) {}
''',
    'tool/framework.dart': '''
export 'package:flutter_test/flutter_test.dart';
''',
    'tool/driving.dart': '''
import 'framework.dart';

void drives(WidgetTester tester) {}
''',
    'test/source_test.mocks.dart': '''
import 'package:memory_project/counter.dart';

class MockCounter implements Counter {
  @override
  int value = 0;

  @override
  void add() {}
}
''',
  };

  /// The violations of the rule in [source], the test file of a project
  /// that has [beside] it and resolves against a stand-in for a test
  /// framework.
  Future<List<ResultViolation>> violationsBeside(
    String source, {
    String path = 'test/source_test.dart',
  }) => violationsOf(
    rule,
    source,
    placed: Placed(path: path, usesFlutter: true, beside: beside),
  );

  group('test_requires_assertion declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'test_requires_assertion');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter test_functions, test and testWidgets by '
        'default', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'test_functions', 'assertion_patterns'],
      );

      final testFunctions = rule.parameterSchema.find('test_functions');
      expect(testFunctions, isA<StringListRuleParameter>());
      expect(testFunctions?.defaultValue, ['test', 'testWidgets']);
    });

    test('the rule parameter assertion_patterns, expect*, verify*, assert*, '
        'check* and fail by default', () {
      final patterns = rule.parameterSchema.find('assertion_patterns');
      expect(patterns, isA<StringListRuleParameter>());
      expect(patterns?.defaultValue, [
        'expect*',
        'verify*',
        'assert*',
        'check*',
        'fail',
      ]);
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(
        rule.documentationAddress.pathSegments.last,
        'test_requires_assertion',
      );
    });
  });

  group('test_requires_assertion reports', () {
    test('a test whose body makes no assertion, at the name of the test '
        'function, with the message and the how-to-fix text of the '
        'rule', () async {
      final violations = await violationsIn('''
void main() {
  test('adds two numbers', () {
    final sum = 1 + 2;
    print(sum);
  });
}
''');

      expect(violations, [reportedAt(2, 3, 'test')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a test whose body is empty', () async {
      final violations = await violationsIn('''
void main() {
  test('does nothing', () {});
  test('returns nothing', () => null);
  test('says what is missing', () {
    // The assertion comes later.
  });
}
''');

      expect(violations, [
        reportedAt(2, 3, 'test'),
        reportedAt(3, 3, 'test'),
        reportedAt(4, 3, 'test'),
      ]);
    });

    test('a test in a group, an asynchronous test and a widget '
        'test', () async {
      final violations = await violationsIn('''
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
''');

      expect(violations, [
        reportedAt(3, 5, 'test'),
        reportedAt(7, 3, 'testWidgets'),
      ]);
    });

    test('a test that only mentions an assertion without calling '
        'it', () async {
      final violations = await violationsIn('''
void main() {
  test('keeps the assertion', () {
    final check = expect;
    print(check);
  });
  test('keeps the assertion of an object', () {
    final check = Robot().verifyTapped;
    print(check);
  });
}

class Robot {
  void verifyTapped() {}
}
''');

      expect(violations, [reportedAt(2, 3, 'test'), reportedAt(6, 3, 'test')]);
    });

    test('a test that only calls helpers of the same file that make no '
        'assertion, directly or through one another', () async {
      final violations = await violationsIn('''
void main() {
  test('loads', () {
    load(3);
  });
  test('loads twice', () {
    loadTwice();
  });
  test('loads by a method', () {
    Loader().load(3);
  });
}

void load(int value) {
  print(value);
}

void loadTwice() {
  load(1);
  load(2);
}

class Loader {
  void load(int value) => print(value);
}
''');

      expect(violations, [
        reportedAt(2, 3, 'test'),
        reportedAt(5, 3, 'test'),
        reportedAt(8, 3, 'test'),
      ]);
    });

    test('a test that only calls functions the file can read, none of which '
        'asserts: one it hands to a helper that calls it, a variable that '
        'holds one, a getter that returns one', () async {
      final violations = await violationsIn('''
void main() {
  test('by a helper that calls what it is given', () {
    run(() {
      print('ran');
    });
  });
  test('by a variable that holds a function', () {
    final step = () {
      print('ran');
    };
    step();
  });
  test('by a variable that is never assigned again', () {
    var step = () {};
    step();
    run(step);
  });
  test('by a getter of the file', () {
    quiet();
  });
}

void run(void Function() action) => action();

void Function() get quiet => () {};
''');

      expect(violations, [
        reportedAt(2, 3, 'test'),
        reportedAt(7, 3, 'test'),
        reportedAt(13, 3, 'test'),
        reportedAt(18, 3, 'test'),
      ]);
    });

    test('a test whose helpers call each other in a circle and none of them '
        'asserts', () async {
      final violations = await violationsIn('''
void main() {
  test('goes round', () {
    ping(3);
  });
}

void ping(int count) {
  if (count > 0) pong(count - 1);
}

void pong(int count) {
  if (count > 0) ping(count - 1);
}
''');

      expect(violations, [reportedAt(2, 3, 'test')]);
    });

    test('a test whose helper makes no assertion, although a function of the '
        'same name in another scope does', () async {
      final violations = await violationsIn('''
void main() {
  void weigh(int value) {
    print(value);
  }

  test('by a local function', () {
    weigh(1);
  });
  test('by a static method', () {
    Probe.weigh(1);
  });
  test('by a method', () {
    Probe().confirm(1);
  });
}

void weigh(int value) {
  expect(value, 1);
}

void confirm(int value) {
  expect(value, 1);
}

class Probe {
  static void weigh(int value) => print(value);

  void confirm(int value) => print(value);
}
''');

      expect(violations, [
        reportedAt(6, 3, 'test'),
        reportedAt(9, 3, 'test'),
        reportedAt(12, 3, 'test'),
      ]);
    });

    test('a test whose calls hold the name of an assertion only inside a '
        'longer name that no pattern matches', () async {
      final violations = await violationsIn('''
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
''');

      expect(violations, [reportedAt(2, 3, 'test')]);
    });

    test('a test whose calls match a pattern only once more than the leading '
        'underscores of their names is left out', () async {
      final violations = await violationsIn('''
void main() {
  test('holds the words', () {
    _unexpected();
    note_expect();
    _re_verify();
  });
}

void _unexpected() {}

void note_expect() {}

void _re_verify() {}
''');

      expect(violations, [reportedAt(2, 3, 'test')]);
    });

    test('the calls that the rule parameter test_functions names, a call of '
        'a variable too, in place of test and testWidgets', () async {
      final violations = await violationsIn(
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
        parameters: {
          'test_functions': ['scenario', 'property'],
        },
      );

      expect(violations, [
        reportedAt(2, 3, 'scenario'),
        reportedAt(5, 3, 'property'),
      ]);
    });

    test('a test without an assertion that is declared through a wrapper '
        'which the rule parameter test_functions names, and not the test '
        'inside the wrapper', () async {
      final violations = await violationsIn(
        '''
void appTest(String description, void Function() body) {
  test(description, () {
    body();
  });
}

void main() {
  appTest('adds', () {
    print(1 + 1);
  });
  appTest('subtracts', () {
    expect(2 - 1, 1);
  });
}
''',
        parameters: {
          'test_functions': ['test', 'appTest'],
        },
      );

      expect(violations, [reportedAt(8, 3, 'appTest')]);
    });

    test('a test that asserts only by a name the rule parameter '
        'assertion_patterns no longer holds', () async {
      final violations = await violationsIn(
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
        parameters: {
          'assertion_patterns': ['check*', '*Matches', 'must'],
        },
      );

      expect(violations, [
        reportedAt(11, 3, 'test'),
        reportedAt(14, 3, 'test'),
        reportedAt(17, 3, 'test'),
      ]);
    });

    test('a test whose call lacks the underscore that a pattern of the rule '
        'parameter assertion_patterns starts with', () async {
      final violations = await violationsIn(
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
        parameters: {
          'assertion_patterns': ['_check*'],
        },
      );

      expect(violations, [reportedAt(2, 3, 'test')]);
    });

    test('every test when the rule parameter assertion_patterns is '
        'empty', () async {
      final violations = await violationsIn(
        '''
void main() {
  test('adds two numbers', () {
    expect(1 + 2, 3);
  });
}
''',
        parameters: {'assertion_patterns': <String>[]},
      );

      expect(violations, [reportedAt(2, 3, 'test')]);
    });
  });

  group('test_requires_assertion does not report', () {
    test('a test whose body calls expect', () async {
      final violations = await violationsIn('''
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
''');

      expect(violations, isEmpty);
    });

    test('a test that asserts with check, on what it returns, or with a '
        'helper whose name starts with it', () async {
      final violations = await violationsIn('''
void main() {
  test('adds', () {
    check(1 + 1).equals(2);
  });
  test('totals', () {
    checkTotals([1, 2]);
  });
}

class Subject<T> {
  void equals(T other) {}
}

Subject<T> check<T>(T value) => Subject<T>();

void checkTotals(List<int> values) {}
''');

      expect(violations, isEmpty);
    });

    test('a test whose assertion stands in a loop, in a callback or in a '
        'local function of its body', () async {
      final violations = await violationsIn('''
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
''');

      expect(violations, isEmpty);
    });

    test('a test whose assertion matches a pattern through the wildcard, '
        'as a function, a method or a variable', () async {
      final violations = await violationsIn('''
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
''');

      expect(violations, isEmpty);
    });

    test('a test whose assertion matches a pattern once the leading '
        'underscores of its name are left out, as a function, a method or '
        'a variable', () async {
      final violations = await violationsIn('''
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
''');

      expect(violations, isEmpty);
    });

    test(
      'a test that calls a helper of the same file whose body asserts, '
      'whatever the helper is called: a function, a local function, a '
      'static method, a method, or a variable that holds a function',
      () async {
        final violations = await violationsIn('''
void main() {
  void isOne(int value) {
    expect(value, 1);
  }

  test('by a function', () {
    isThree(3);
  });
  test('by a local function of main', () {
    isOne(1);
  });
  test('by a static method', () {
    Probe.isTwo(2);
  });
  test('by a method', () {
    Probe().isFour(4);
  });
  test('by a variable', () {
    isFive(5);
  });
  test('by a variable of an object', () {
    Probe().isSix(6);
  });
}

void isThree(int value) {
  expect(value, 3);
}

final void Function(int value) isFive = (value) {
  expect(value, 5);
};

class Probe {
  final void Function(int value) isSix = (value) => expect(value, 6);

  static void isTwo(int value) => expect(value, 2);

  void isFour(int value) {
    assert(value == 4);
  }
}
''');

        expect(violations, isEmpty);
      },
    );

    test(
      'a test that reaches the assertion through several helpers of the '
      'same file, and through helpers that call each other in a circle',
      () async {
        final violations = await violationsIn('''
void main() {
  test('through three', () {
    outer();
  });
  test('round', () {
    ping(3);
  });
  test('round from the other side', () {
    pong(3);
  });
}

void outer() => middle();

void middle() => inner();

void inner() => expect(1, 1);

void ping(int count) {
  if (count > 0) pong(count - 1);
  expect(count >= 0, true);
}

void pong(int count) => ping(count);
''');

        expect(violations, isEmpty);
      },
    );

    test('a test that hands a helper of the same file whose body asserts on '
        'as a callback, without calling it', () async {
      final violations = await violationsIn('''
void main() {
  test('by a function', () {
    each([1, 2], isPositive);
  });
  test('by a method', () {
    each([1, 2], Probe().isPositive);
  });
}

void each(List<int> values, void Function(int value) body) {}

void isPositive(int value) => expect(value > 0, true);

class Probe {
  void isPositive(int value) => expect(value > 0, true);
}
''');

      expect(violations, isEmpty);
    });

    test('a test that calls a method by a name under which a class of the '
        'same file has a method that asserts, whatever the type of the '
        'object is: the object may be of that class', () async {
      final violations = await violationsIn('''
void main() {
  test('by the type above it', () {
    final Base probe = Sub();
    probe.settle(1);
  });
  test('by no type', () {
    final dynamic probe = Sub();
    probe.settle(1);
  });
}

class Base {
  void settle(int value) {}
}

class Sub extends Base {
  @override
  void settle(int value) => expect(value, 1);
}
''');

      expect(violations, isEmpty);
    });

    test('a test that calls fail, or that has an assert statement', () async {
      final violations = await violationsIn('''
void main() {
  test('is not reached', () {
    fail('This test always fails.');
  });
  test('holds', () {
    assert(1 + 1 == 2);
  });
}
''');

      expect(violations, isEmpty);
    });

    test('a call of a test function that has no function literal among its '
        'arguments, and a method of that name on an object', () async {
      final violations = await violationsIn('''
void main() {
  test('by its name', body);
  Probe().test('a method', () {});
}

void body() {}

class Probe {
  void test(String description, void Function() body) {}
}
''');

      expect(violations, isEmpty);
    });

    test('a function literal handed to a call that declares no '
        'test', () async {
      final violations = await violationsIn('''
void main() {
  setUp(() {});
  group('nothing yet', () {});
}

void setUp(void Function() body) {}
''');

      expect(violations, isEmpty);
    });

    test('anything when the rule parameter test_functions is empty', () async {
      final violations = await violationsIn(
        '''
void main() {
  test('does nothing', () {});
}
''',
        parameters: {'test_functions': <String>[]},
      );

      expect(violations, isEmpty);
    });

    test('a test in a function that is given the body of the test and calls '
        'it, as the wrapper of a project does', () async {
      final violations = await violationsIn('''
void appTest(String description, Future<void> Function(Object tester) body) {
  testWidgets(description, (tester) async {
    await prepare();
    await body(tester);
  });
}

void runs(String description, void Function() body) {
  test(description, () => body.call());
}

void main() {
  appTest('adds', (tester) async {
    expect(tester, tester);
  });
}

Future<void> prepare() async {}
''');

      expect(violations, isEmpty);
    });

    test('a test that calls a function out of a table of cases: of an entry, '
        'of a callback, of a loop, by an index and by a copy', () async {
      final violations = await violationsIn('''
void declare(Map<String, void Function()> cases, List<void Function()> steps) {
  for (final entry in cases.entries) {
    test(entry.key, () {
      entry.value();
    });
  }
  cases.forEach((name, body) {
    test(name, () => body());
  });
  for (final step in steps) {
    test('a step', () {
      step();
    });
  }
  test('the first step', () {
    steps[0]();
  });
  test('a copy of the last step', () {
    final last = steps.last;
    last();
  });
}
''');

      expect(violations, isEmpty);
    });

    test('a test that calls a variable whose function the file does not say: '
        'a late variable, a variable that is assigned again, a field that a '
        'constructor sets, and a name without a type', () async {
      final violations = await violationsIn('''
late void Function() shared;

void main() {
  late void Function() probe;
  var later = () {};
  setUp(() {
    probe = () {
      expect(1, 1);
    };
    later = () {
      expect(2, 2);
    };
  });
  test('by a late variable', () {
    probe();
  });
  test('by a variable that is assigned again', () {
    later();
  });
  test('by a variable of the file', () {
    shared();
  });
  for (final each in [Case((value) => expect(value, 1))]) {
    test('by a field', () {
      each.body(1);
    });
  }
}

void declare(dynamic body) {
  test('by a name without a type', () {
    body();
  });
}

void setUp(void Function() body) {}

class Case {
  Case(this.body);

  final void Function(int value) body;
}
''');

      expect(violations, isEmpty);
    });

    test('a test that hands on a function it was given from outside, without '
        'calling it', () async {
      final violations = await violationsIn('''
void declare(void Function() body) {
  test('handed on', () {
    run(body);
  });
}

void run(void Function() action) => action();
''');

      expect(violations, isEmpty);
    });

    test('a call of something that is only named like a test function: a '
        'method of the class the call stands in, a parameter and a local '
        'function', () async {
      final violations = await violationsIn('''
class Rules {
  bool test(String name, bool Function() predicate) => predicate();

  bool all() => test('first', () => true) && test('second', () => false);
}

void declare(void Function(String name, void Function() body) test) {
  test('by a parameter', () {});
}

void main() {
  void test(String name, void Function() body) {}

  test('by a local function', () {});
}
''');

      expect(violations, isEmpty);
    });
  });

  group('test_requires_assertion, in a project of several files,', () {
    group('does not report', () {
      test('a test that calls a helper which another file of the test '
          'directory declares, whatever it is called and whatever it does: a '
          'function, a method, an object that is called, an extension, and a '
          'function that is handed on', () async {
        final violations = await violationsBeside('''
import 'package:flutter_test/flutter_test.dart';

import 'support/helpers.dart';

void main() {
  test('by a function', () {
    shouldBeOne(1);
  });
  test('by a function that asserts nothing', () {
    prepare();
  });
  test('by a method', () {
    Harness().run();
  });
  test('by an object that is called', () {
    final harness = Harness();
    harness();
  });
  testWidgets('by an extension', (tester) async {
    await tester.pumpApp();
  });
  test('handed on', () {
    [1].forEach(shouldBeOne);
  });
}
''');

        expect(violations, isEmpty);
      });

      test('a test that calls a helper of a library outside the test '
          'directories which can see a test framework, by an import of its '
          'own or through an export', () async {
        final violations = await violationsBeside('''
import 'package:flutter_test/flutter_test.dart';

import '../tool/driving.dart';
import '../tool/settling.dart';

void main() {
  testWidgets('by its own import', (tester) async {
    settles(tester);
  });
  testWidgets('through an export', (tester) async {
    drives(tester);
  });
}
''');

        expect(violations, isEmpty);
      });

      test('a call of a function named like a test function that neither a '
          'test framework nor a file of the test side declares', () async {
        final violations = await violationsOf(rule, '''
bool test(String name, bool Function() predicate) => predicate();

bool all() => test('first', () => true) && test('second', () => false);
''');

        expect(violations, isEmpty);
      });
    });

    group('reports', () {
      test('a test that only calls what no file of the test side declares: '
          'the code under test, the SDK, a package that is no test framework, '
          'a function of the framework that no pattern matches, and a '
          'generated mock', () async {
        final violations = await violationsBeside('''
import 'package:memory_project/counter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'source_test.mocks.dart';

void main() {
  test('by the code under test', () {
    increment(1);
    Counter().add();
  });
  test('by the SDK', () {
    print([3, 1].first);
  });
  test('by a package', () {
    TextEditingController().clear();
  });
  testWidgets('by the framework', (tester) async {
    await tester.pumpWidget('a widget');
  });
  test('by a generated mock', () {
    MockCounter().add();
  });
}
''');

        expect(violations, [
          reportedAt(8, 3, 'test'),
          reportedAt(12, 3, 'test'),
          reportedAt(15, 3, 'test'),
          reportedAt(18, 3, 'testWidgets'),
          reportedAt(21, 3, 'test'),
        ]);
      });

      test('a test without an assertion in a file outside the test '
          "directories, declared with a test framework's function", () async {
        final violations = await violationsBeside('''
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('starts', (tester) async {
    await tester.pumpWidget('the app');
  });
}
''', path: 'tool/smoke.dart');

        expect(violations, [reportedAt(4, 3, 'testWidgets')]);
      });
    });
  });

  group("test_requires_assertion, in assay's engine,", () {
    test('is silenced by a justified suppression directly above the line of '
        'the test', () async {
      final violations = await violationsIn('''
void main() {
  // The page only has to build; the golden test asserts on how it looks.
  // ignore: assay/test_requires_assertion
  test('builds', () {
    print('built');
  });
  test('builds again', () {
    print('built');
  });
}
''');

      expect(violations, [reportedAt(7, 3, 'test')]);
    });
  });
}
