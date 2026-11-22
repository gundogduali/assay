import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `no_magic_number`. They state the same places
/// as the own-harness tests in `no_magic_number_test.dart`; the two files are
/// kept in step.
void main() {
  const rule = NoMagicNumber();

  /// The range of [number], a number as it is written, which starts at
  /// [line]:[column].
  ViolationRange at(int line, int column, String number) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + number.length,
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

  group('no_magic_number reports in the analyzer host', () {
    test('a number in an expression, at the literal, at info severity, with '
        'the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
bool isAdult(int age) => age >= 18;
''',
          [at(1, 33, '18')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.severity, Severity.info);
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a double, a hexadecimal number, a number with digit separators '
        'and a number with an exponent', () async {
      await expectViolations(
        '''
double area(double radius) => 3.14159 * radius * radius;

int lowByte(int value) => value & 0xFF;

int budget() => 1_000_000;

double tolerance() => 1e-9;
''',
        [
          at(1, 31, '3.14159'),
          at(3, 35, '0xFF'),
          at(5, 17, '1_000_000'),
          at(7, 23, '1e-9'),
        ],
      );
    });

    test('a number as an argument, in a list, as an index and in a case of '
        'a switch', () async {
      await expectViolations(
        '''
class Retry {
  Retry(this.attempts);

  final int attempts;
}

Retry retry() => Retry(5);

List<int> steps() => [8, 16, 24];

String fourth(List<String> names) => names[3];

String label(int status) {
  switch (status) {
    case 404:
      return 'missing';
    default:
      return 'other';
  }
}
''',
        [
          at(7, 24, '5'),
          at(9, 23, '8'),
          at(9, 26, '16'),
          at(9, 30, '24'),
          at(11, 44, '3'),
          at(15, 10, '404'),
        ],
      );
    });

    test('the initializer of a variable that is not a constant', () async {
      await expectViolations(
        '''
final timeout = 30;

var retries = 5;

class Page {
  int size = 20;

  static final limit = 500;
}

int twice() {
  final base = 21;
  return base * 2;
}
''',
        [
          at(1, 17, '30'),
          at(3, 15, '5'),
          at(6, 14, '20'),
          at(8, 24, '500'),
          at(12, 16, '21'),
        ],
      );
    });

    test('a negative number, from its minus sign on', () async {
      await expectViolations(
        '''
int floor() => -5;

double offset() => -3.5;

int below(int value) => value - 7;
''',
        [at(1, 16, '-5'), at(3, 20, '-3.5'), at(5, 33, '7')],
      );
    });

    test('each number of one expression', () async {
      await expectViolations(
        '''
int seconds(int hours) => hours * 60 * 60;
''',
        [at(1, 35, '60'), at(1, 40, '60')],
      );
    });

    test('a number in a constant expression that is not the declaration of '
        'a constant', () async {
      await expectViolations(
        '''
class Box {
  const Box(this.size);

  final int size;
}

Box box() => const Box(40);

List<int> sizes() => const [8, 16];
''',
        [at(7, 24, '40'), at(9, 29, '8'), at(9, 32, '16')],
      );
    });

    test('a number in a member of an enum', () async {
      await expectViolations(
        '''
enum Shape {
  triangle(3),
  square(4);

  const Shape(this.sides);

  final int sides;

  int get angleSum => (sides - 2) * 180;
}
''',
        [at(9, 37, '180')],
      );
    });

    test('a number that allowed does not list, when allowed is not the '
        'default', () async {
      await expectViolations(
        '''
int percent(int part, int whole) => part * 100 ~/ whole + 1;

double half(double value) => value * 0.5 - 0;
''',
        [at(1, 59, '1'), at(3, 44, '0')],
        parameters: {
          'allowed': [100, 0.5],
        },
      );
    });

    test('every number when allowed is empty', () async {
      await expectViolations(
        '''
int next(int value) => value + 1;

bool isEmpty(int length) => length == 0;
''',
        [at(1, 32, '1'), at(3, 39, '0')],
        parameters: {'allowed': <num>[]},
      );
    });

    test('a negative number whose positive value is allowed', () async {
      await expectViolations(
        '''
int previous(int value) => value + -1;

int ahead(int value) => value - -3;
''',
        [at(3, 33, '-3')],
        parameters: {
          'allowed': [-1, 3],
        },
      );
    });
  });

  group('no_magic_number does not report in the analyzer host', () {
    test('the numbers -1, 0, 1 and 2', () async {
      await expectViolations('''
int indexOf(List<String> names, String name) {
  for (var index = 0; index < names.length; index += 1) {
    if (names[index] == name) return index;
  }
  return -1;
}

int twice(int value) => value * 2;
''', const []);
    });

    test('an allowed number that is written another way', () async {
      await expectViolations('''
double full() => 1.0;

double none() => 0.0;

double back() => -1.0;

int pair() => 0x2;

double twice(double value) => value * 2e0;
''', const []);
    });

    test('a number in the declaration of a constant', () async {
      await expectViolations('''
const maxAttempts = 5;

const sizes = [8, 16, 24];

const timeout = Duration(seconds: 30);

class Page {
  static const size = 20;

  static const double ratio = 16 / 9;
}

int area() {
  const side = 12;
  return side * side;
}
''', const []);
    });

    test('a number in the default value of a parameter', () async {
      await expectViolations('''
class Retry {
  const Retry({this.attempts = 3, this.delay = const Duration(seconds: 5)});

  final int attempts;
  final Duration delay;
}

int padded(int length, [int width = 80]) => length + width;

void wait({Duration timeout = const Duration(milliseconds: 250)}) {}
''', const []);
    });

    test('a number in an annotation', () async {
      await expectViolations('''
class Limit {
  const Limit(this.value, {this.burst = 0});

  final int value;
  final int burst;
}

@Limit(100, burst: 20)
void send() {}

class Queue {
  @Limit(8)
  void push() {}
}
''', const []);
    });

    test('a number an enum value is declared with', () async {
      await expectViolations('''
enum Status {
  ok(200),
  missing(404),
  failed.named(code: 500);

  const Status([this.code = 0]) : fallback = 0;
  const Status.named({required this.code}) : fallback = 1;

  final int code;
  final int fallback;
}
''', const []);
    });

    test('a number that allowed lists, when allowed is not the '
        'default', () async {
      await expectViolations(
        '''
int percent(int part, int whole) => part * 100 ~/ whole;

double half(double value) => value * 0.5;

int kilo(int value) => value * 1000 - -40;
''',
        const [],
        parameters: {
          'allowed': [100, 0.5, 1000.0, -40],
        },
      );
    });

    test('digits in a string, in a name or in a comment', () async {
      await expectViolations('''
// The server answers 503 while it restarts.

/// Port 8080 is the default.
const label = 'Error 404';

String base64Name(String utf8Text) => 'sha256 of \$utf8Text';
''', const []);
    });
  });
}
