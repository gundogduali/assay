import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AvoidUnusedParameters();

  /// A violation that covers [name], the name of a parameter, which starts at
  /// [line]:[column].
  Matcher reportedAt(int line, int column, String name) => isViolationOf(
    'avoid_unused_parameters',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + name.length,
    ),
  );

  group('avoid_unused_parameters declares', () {
    test('that it is an advisory Dart rule', () {
      expect(rule.name, 'avoid_unused_parameters');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
    });

    test('no rule parameters beyond the common two', () {
      expect(rule.parameterSchema.own, isEmpty);
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude'],
      );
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
        'avoid_unused_parameters',
      );
    });
  });

  group('avoid_unused_parameters reports', () {
    test('a parameter of a function that its body never uses, at its name, '
        'with the message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
int twice(int value, int unused) => value * 2;
''');

      expect(violations, [reportedAt(1, 26, 'unused')]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a parameter of a method, of a static method, of a setter and of '
        'an operator', () async {
      final violations = await violationsOf(rule, '''
class Meter {
  int total = 0;

  void add(int amount, String label) {
    total += amount;
  }

  static Meter create(int start) => Meter();

  set limit(int value) {}

  Meter operator +(Meter other) => this;
}
''');

      expect(violations, [
        reportedAt(4, 31, 'label'),
        reportedAt(8, 27, 'start'),
        reportedAt(10, 17, 'value'),
        reportedAt(12, 26, 'other'),
      ]);
    });

    test('a parameter of a constructor that neither its initializers nor '
        'its body use', () async {
      final violations = await violationsOf(rule, '''
class Point {
  Point(int x, int y, int scale) : x = x, y = y;

  Point.origin(int unused) : this(0, 0, 1);

  factory Point.parse(String text, String separator) {
    return Point(text.length, 0, 1);
  }

  final int x;
  final int y;
}
''');

      expect(violations, [
        reportedAt(2, 27, 'scale'),
        reportedAt(4, 20, 'unused'),
        reportedAt(6, 43, 'separator'),
      ]);
    });

    test('an optional positional parameter and a named parameter', () async {
      final violations = await violationsOf(rule, r'''
String greet(String name, [String? title]) => 'Hello, $name';

String label(String text, {bool upper = false, required int width}) => text;
''');

      expect(violations, [
        reportedAt(1, 36, 'title'),
        reportedAt(3, 33, 'upper'),
        reportedAt(3, 61, 'width'),
      ]);
    });

    test('a parameter of a local function', () async {
      final violations = await violationsOf(rule, '''
int sum(List<int> values) {
  int weigh(int value, int weight) => value;

  return values.map((value) => weigh(value, 1)).length;
}
''');

      expect(violations, [reportedAt(2, 28, 'weight')]);
    });

    test(
      'a parameter of a function that is only ever called, beside a '
      'function of the same name in another scope that is handed on',
      () async {
        final violations = await violationsOf(rule, '''
void record(int value, String label) {
  print(value);
}

void each(List<int> values, void Function(int value) body) {
  for (final value in values) {
    body(value);
  }
}

void recordAll(List<int> values) {
  void record(int value) {
    print('recorded');
  }

  each(values, record);
}

void recordOne() => record(1, 'one');
''');

        expect(violations, [reportedAt(1, 31, 'label')]);
      },
    );

    test('a parameter of a function that a documentation comment names and '
        'every use calls', () async {
      final violations = await violationsOf(rule, '''
/// Counts like [count], which is handed on nowhere.
int total(List<int> values) => values.length + count(values, 0);

int count(List<int> values, int start) => values.length;
''');

      expect(violations, [reportedAt(4, 33, 'start')]);
    });

    test('a parameter that only a documentation comment names, and one '
        'that a variable of the same name hides', () async {
      final violations = await violationsOf(rule, '''
/// Prints a greeting; [name] is the person to greet.
void greet(String name) {
  /// Says hello to [name].
  void hello() => print('Hello');

  hello();
}

int count(int value) {
  return [1, 2].map((value) => value + 1).length;
}
''');

      expect(violations, [
        reportedAt(2, 19, 'name'),
        reportedAt(9, 15, 'value'),
      ]);
    });

    test('a function-typed parameter, at its name, and not the parameters '
        'of its type', () async {
      final violations = await violationsOf(rule, '''
void run(void Function(int code) task) {}

void each(void callback(int item)) {}
''');

      expect(violations, [
        reportedAt(1, 34, 'task'),
        reportedAt(3, 16, 'callback'),
      ]);
    });

    test('the arguments of main that its body never reads', () async {
      final violations = await violationsOf(rule, '''
void main(List<String> arguments) {
  print('started');
}
''');

      expect(violations, [reportedAt(1, 24, 'arguments')]);
    });

    test('a parameter of a member of a mixin, an extension, an extension '
        'type and an enum', () async {
      final violations = await violationsOf(rule, '''
mixin Logging {
  void log(String text, int level) => print(text);
}

extension Shout on String {
  String shout(int times) => this;
}

extension type Id(int value) {
  bool matches(Id other) => true;
}

enum Level {
  low(1),
  high(2);

  const Level(int weight);
}
''');

      expect(violations, [
        reportedAt(2, 29, 'level'),
        reportedAt(6, 20, 'times'),
        reportedAt(10, 19, 'other'),
        reportedAt(17, 19, 'weight'),
      ]);
    });

    test('a parameter of a function or a method that is only ever called, also '
        'where it is called through its call method', () async {
      final violations = await violationsOf(rule, '''
void onCalled(int unused) {}

class Probe {
  void onEvent(int unused) {}

  static void onStart(int unused) {}

  void run() {
    onCalled.call(1);
    onEvent.call(2);
    this.onEvent.call(3);
    Probe.onStart.call(4);
  }
}
''');

      expect(violations, [
        reportedAt(1, 19, 'unused'),
        reportedAt(4, 20, 'unused'),
        reportedAt(6, 27, 'unused'),
      ]);
    });
  });

  group('avoid_unused_parameters does not report', () {
    test('a parameter that its body reads, assigns, puts into a string or '
        'names in a nested function', () async {
      final violations = await violationsOf(rule, r'''
int twice(int value) => value * 2;

int next(int counter) {
  counter++;
  return 0;
}

void reset(int counter) {
  counter = 0;
}

void swap(int left, int right) {
  (left, right) = (1, 2);
}

String greet(String name) => 'Hello, $name';

void later(String text) {
  void show() => print(text);

  show();
}

Iterable<int> scaled(List<int> values, int factor) =>
    values.map((value) => value * factor);
''');

      expect(violations, isEmpty);
    });

    test('a parameter of a constructor that an initializer, an assert, a '
        'call of another constructor or its body uses', () async {
      final violations = await violationsOf(rule, '''
class Point {
  Point(int x, int y, int scale) : assert(scale > 0), x = x, y = y;

  Point.diagonal(int both) : this(both, both, 1);

  Point.logged(this.x, this.y, String label) {
    print(label);
  }

  final int x;
  final int y;
}

class Point3 extends Point {
  Point3(int x, int y, int depth) : z = depth, super(x, y, 1);

  final int z;
}
''');

      expect(violations, isEmpty);
    });

    test('an initializing formal and a super parameter', () async {
      final violations = await violationsOf(rule, '''
class Point {
  Point(this.x, {required this.y});

  final int x;
  final int y;
}

class Named extends Point {
  Named(super.x, {required super.y, required this.name});

  final String name;
}
''');

      expect(violations, isEmpty);
    });

    test('a parameter of an override, with the annotation or without '
        'it', () async {
      final violations = await violationsOf(rule, '''
abstract class Shape {
  double scaled(double factor);

  set border(double width);
}

class Dot extends Shape {
  @override
  double scaled(double factor) => 0;

  @override
  set border(double width) {}

  @override
  bool operator ==(Object other) => true;

  @override
  int get hashCode => 0;
}

class Line implements Shape {
  double scaled(double factor) => 1;

  set border(double width) {}
}

mixin Flat on Shape {
  @override
  double scaled(double factor) => 2;
}

class Base {
  void visit(int depth) {
    print(depth);
  }
}

class Leaf extends Base {
  @override
  void visit(int depth) {}
}
''');

      expect(violations, isEmpty);
    });

    test('a wildcard-named parameter', () async {
      final violations = await violationsOf(rule, '''
void ignore(Object? _) {}

int first(int value, int _, int __) => value;

class Sink {
  Sink(Object? _);

  void add(Object? _, Object? ___) {}
}
''');

      expect(violations, isEmpty);
    });

    test('a parameter of a declaration with no body: an abstract member or '
        'an external declaration', () async {
      final violations = await violationsOf(rule, '''
abstract class Store {
  void save(String key, Object? value);

  set limit(int value);

  int operator [](int index);
}

external int nativeAdd(int a, int b);

class Clock {
  external Clock(int offset);

  external int now(bool utc);
}
''');

      expect(violations, isEmpty);
    });

    test('a parameter of a factory constructor that redirects', () async {
      final violations = await violationsOf(rule, '''
class Shape {
  const factory Shape(double size) = Square;
}

class Square implements Shape {
  const Square(this.size);

  final double size;
}
''');

      expect(violations, isEmpty);
    });

    test('a parameter of a function literal', () async {
      final violations = await violationsOf(rule, '''
final sizes = ['a', 'b'].map((text) => 1).toList();

final twice = (int value, int unused) => value * 2;

void run(void Function(int code, String text) callback) => callback(0, '');

void start() {
  run((code, text) {});
}
''');

      expect(violations, isEmpty);
    });

    test('a parameter of a function type, in a type alias or in a '
        'function-typed parameter', () async {
      final violations = await violationsOf(rule, '''
typedef Handler = void Function(int code, String text);

typedef void Legacy(int code);

void run(void callback(int item), Handler handler, Legacy legacy) {
  callback(1);
  handler(1, '');
  legacy(1);
}
''');

      expect(violations, isEmpty);
    });

    test('the representation of an extension type', () async {
      final violations = await violationsOf(rule, '''
extension type Id(int value) {}
''');

      expect(violations, isEmpty);
    });

    test('a parameter of a function or a method that is handed on as a '
        'value in the same file: as an argument, stored in a variable or '
        'in a list, returned, compared, or as a default value', () async {
      final violations = await violationsOf(rule, '''
void each(List<int> values, void Function(int value) body) {
  for (final value in values) {
    body(value);
  }
}

void onValue(int value) {}

void onStored(int value) {}

void onListed(int value) {}

void onReturned(int value) {}

void onCompared(int value) {}

void Function(int value) wire(List<int> values) {
  each(values, onValue);
  final stored = onStored;
  final listed = [onListed];
  print([stored, listed, onCompared == stored]);
  return onReturned;
}

class Listener {
  Listener({this.handler = onDefault});

  final void Function(int value) handler;

  static void onDefault(int value) {}

  void onEvent(int value) {}

  void onOther(int value) {}

  void listenTo(List<int> values) => each(values, onEvent);
}

void listenWith(Listener listener, List<int> values) =>
    each(values, listener.onOther);
''');

      expect(violations, isEmpty);
    });

    test('a parameter of a constructor that is handed on as a value in the '
        'same file', () async {
      final violations = await violationsOf(rule, '''
class Label {
  Label(int index);

  Label.of(int index, String text);
}

List<Label> labels(List<int> indexes) => indexes.map(Label.new).toList();

final Label Function(int index, String text) labelOf = Label.of;
''');

      expect(violations, isEmpty);
    });
  });
}
