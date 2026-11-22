import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = NoMagicNumber();

  /// A violation that covers [number], a number as it is written, which
  /// starts at [line]:[column].
  Matcher reportedAt(int line, int column, String number) => isViolationOf(
    'no_magic_number',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + number.length,
    ),
  );

  group('no_magic_number declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'no_magic_number');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter allowed, -1, 0, 1 and 2 by default', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'allowed'],
      );

      final allowed = rule.parameterSchema.find('allowed');
      expect(allowed, isA<NumberListRuleParameter>());
      expect(allowed?.defaultValue, [-1, 0, 1, 2]);
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });

    test('the address of its documentation page', () {
      expect(rule.documentationAddress.pathSegments.last, 'no_magic_number');
    });
  });

  group('no_magic_number reports', () {
    test('a number in an expression, at the literal, with the message and '
        'the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
bool isAdult(int age) => age >= 18;
''');

      expect(violations, [reportedAt(1, 33, '18')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a double, a hexadecimal number, a number with digit separators '
        'and a number with an exponent', () async {
      final violations = await violationsOf(rule, '''
double area(double radius) => 3.14159 * radius * radius;

int lowByte(int value) => value & 0xFF;

int budget() => 1_000_000;

double tolerance() => 1e-9;
''');

      expect(violations, [
        reportedAt(1, 31, '3.14159'),
        reportedAt(3, 35, '0xFF'),
        reportedAt(5, 17, '1_000_000'),
        reportedAt(7, 23, '1e-9'),
      ]);
    });

    test('a number as an argument, in a list, as an index and in a case of '
        'a switch', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(7, 24, '5'),
        reportedAt(9, 23, '8'),
        reportedAt(9, 26, '16'),
        reportedAt(9, 30, '24'),
        reportedAt(11, 44, '3'),
        reportedAt(15, 10, '404'),
      ]);
    });

    test('the initializer of a variable that is not a constant', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(1, 17, '30'),
        reportedAt(3, 15, '5'),
        reportedAt(6, 14, '20'),
        reportedAt(8, 24, '500'),
        reportedAt(12, 16, '21'),
      ]);
    });

    test('a negative number, from its minus sign on', () async {
      final violations = await violationsOf(rule, '''
int floor() => -5;

double offset() => -3.5;

int below(int value) => value - 7;
''');

      expect(violations, [
        reportedAt(1, 16, '-5'),
        reportedAt(3, 20, '-3.5'),
        reportedAt(5, 33, '7'),
      ]);
    });

    test('each number of one expression', () async {
      final violations = await violationsOf(rule, '''
int seconds(int hours) => hours * 60 * 60;
''');

      expect(violations, [reportedAt(1, 35, '60'), reportedAt(1, 40, '60')]);
    });

    test('a number in a constant expression that is not the declaration of '
        'a constant', () async {
      final violations = await violationsOf(rule, '''
class Box {
  const Box(this.size);

  final int size;
}

Box box() => const Box(40);

List<int> sizes() => const [8, 16];
''');

      expect(violations, [
        reportedAt(7, 24, '40'),
        reportedAt(9, 29, '8'),
        reportedAt(9, 32, '16'),
      ]);
    });

    test('a number in a member of an enum', () async {
      final violations = await violationsOf(rule, '''
enum Shape {
  triangle(3),
  square(4);

  const Shape(this.sides);

  final int sides;

  int get angleSum => (sides - 2) * 180;
}
''');

      expect(violations, [reportedAt(9, 37, '180')]);
    });

    test('a number that allowed does not list, when allowed is not the '
        'default', () async {
      final violations = await violationsOf(
        rule,
        '''
int percent(int part, int whole) => part * 100 ~/ whole + 1;

double half(double value) => value * 0.5 - 0;
''',
        parameters: {
          'allowed': [100, 0.5],
        },
      );

      expect(violations, [reportedAt(1, 59, '1'), reportedAt(3, 44, '0')]);
    });

    test('every number when allowed is empty', () async {
      final violations = await violationsOf(
        rule,
        '''
int next(int value) => value + 1;

bool isEmpty(int length) => length == 0;
''',
        parameters: {'allowed': <num>[]},
      );

      expect(violations, [reportedAt(1, 32, '1'), reportedAt(3, 39, '0')]);
    });

    test('a negative number whose positive value is allowed', () async {
      final violations = await violationsOf(
        rule,
        '''
int previous(int value) => value + -1;

int ahead(int value) => value - -3;
''',
        parameters: {
          'allowed': [-1, 3],
        },
      );

      expect(violations, [reportedAt(3, 33, '-3')]);
    });
  });

  group('no_magic_number does not report', () {
    test('the numbers -1, 0, 1 and 2', () async {
      final violations = await violationsOf(rule, '''
int indexOf(List<String> names, String name) {
  for (var index = 0; index < names.length; index += 1) {
    if (names[index] == name) return index;
  }
  return -1;
}

int twice(int value) => value * 2;
''');

      expect(violations, isEmpty);
    });

    test('an allowed number that is written another way', () async {
      final violations = await violationsOf(rule, '''
double full() => 1.0;

double none() => 0.0;

double back() => -1.0;

int pair() => 0x2;

double twice(double value) => value * 2e0;
''');

      expect(violations, isEmpty);
    });

    test('a number in the declaration of a constant', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a number in the default value of a parameter', () async {
      final violations = await violationsOf(rule, '''
class Retry {
  const Retry({this.attempts = 3, this.delay = const Duration(seconds: 5)});

  final int attempts;
  final Duration delay;
}

int padded(int length, [int width = 80]) => length + width;

void wait({Duration timeout = const Duration(milliseconds: 250)}) {}
''');

      expect(violations, isEmpty);
    });

    test('a number in an annotation', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a number an enum value is declared with', () async {
      final violations = await violationsOf(rule, '''
enum Status {
  ok(200),
  missing(404),
  failed.named(code: 500);

  const Status([this.code = 0]) : fallback = 0;
  const Status.named({required this.code}) : fallback = 1;

  final int code;
  final int fallback;
}
''');

      expect(violations, isEmpty);
    });

    test('a number that allowed lists, when allowed is not the '
        'default', () async {
      final violations = await violationsOf(
        rule,
        '''
int percent(int part, int whole) => part * 100 ~/ whole;

double half(double value) => value * 0.5;

int kilo(int value) => value * 1000 - -40;
''',
        parameters: {
          'allowed': [100, 0.5, 1000.0, -40],
        },
      );

      expect(violations, isEmpty);
    });

    test('digits in a string, in a name or in a comment', () async {
      final violations = await violationsOf(rule, r'''
// The server answers 503 while it restarts.

/// Port 8080 is the default.
const label = 'Error 404';

String base64Name(String utf8Text) => 'sha256 of $utf8Text';
''');

      expect(violations, isEmpty);
    });
  });
}
