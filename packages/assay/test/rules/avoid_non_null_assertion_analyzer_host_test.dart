import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `avoid_non_null_assertion`. They state the same
/// places as the own-harness tests in `avoid_non_null_assertion_test.dart`;
/// the two files are kept in step.
void main() {
  const rule = AvoidNonNullAssertion();

  ViolationRange at(int line, int column) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + 1,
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

  group('avoid_non_null_assertion reports in the analyzer host', () {
    test('a null assertion on a variable', () async {
      await expectViolations(
        '''
int length(String? text) {
  return text!.length;
}
''',
        [at(2, 14)],
      );
    });

    test('the operator itself, with the message and the how-to-fix '
        'text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
String same(String? text) => text!;
''',
          [at(1, 34)],
        );

        final diagnostic = host.result.diagnostics.single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('a null assertion before an index, a call and a cascade', () async {
      await expectViolations(
        '''
int first(List<int>? numbers) => numbers![0];

int run(int Function()? callback) => callback!();

void fill(List<int>? numbers) {
  numbers!..add(1);
}
''',
        [at(1, 41), at(3, 46), at(6, 10)],
      );
    });

    test('a null assertion on the result of a call or a lookup', () async {
      await expectViolations(
        '''
int parsed(String text) => int.tryParse(text)!;

int looked(Map<String, int> ages) => ages['ada']!;
''',
        [at(1, 46), at(3, 49)],
      );
    });

    test('each null assertion of a chain, in source order', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
}

Node third(Node? node) => node!.next!.next!;
''',
        [at(5, 31), at(5, 37), at(5, 43)],
      );
    });

    test('a null assertion on the target of an assignment', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
}

void cut(Node? node) {
  node!.next = null;
}
''',
        [at(6, 7)],
      );
    });

    test('a null-assert pattern in a switch, an if-case and a '
        'declaration', () async {
      await expectViolations(
        '''
int inSwitch(int? value) => switch (value) {
  final present! => present,
};

int inIfCase((int?, int) pair) {
  if (pair case (final left!, final right)) {
    return left + right;
  }
  return 0;
}

int inDeclaration((int?, int) pair) {
  final (left!, right) = pair;
  return left + right;
}
''',
        [at(2, 16), at(6, 28), at(13, 14)],
      );
    });
  });

  group('avoid_non_null_assertion does not report in the analyzer host', () {
    test('logical negation', () async {
      await expectViolations('''
bool not(bool flag) => !flag;

bool notEmpty(String text) => !text.isEmpty;
''', const []);
    });

    test('the not-equal operator', () async {
      await expectViolations('''
bool differ(int? left, int? right) => left != right;

bool present(int? value) => value != null;
''', const []);
    });

    test('the negated type test', () async {
      await expectViolations('''
bool notText(Object? value) => value is! String;
''', const []);
    });

    test('null-aware operators and the null-check pattern', () async {
      await expectViolations('''
int? length(String? text) => text?.length;

int orZero(int? value) => value ?? 0;

int filled(int? value) {
  var current = value;
  current ??= 0;
  return current;
}

int checked(int? value) => switch (value) {
  final present? => present,
  _ => 0,
};
''', const []);
    });

    test('an exclamation mark in a string or a comment', () async {
      await expectViolations(r'''
// Careful! This comment is not code.

/// Greets loudly!
String greeting(String name) => 'Hello, $name!';
''', const []);
    });
  });

  group('avoid_non_null_assertion in the analyzer host does not report '
      'what a real project met as false positives:', () {
    test('an assertion after an early exit on the same property', () async {
      await expectViolations('''
class User {}

class Credential {
  User? user;
}

class Auth {
  Future<Credential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async => Credential();
}

class UserNotFoundException implements Exception {
  UserNotFoundException({required this.exception});

  final Exception exception;
}

class Repository {
  Repository(this._firebaseAuth);

  final Auth _firebaseAuth;

  Future<User> signIn(String email, String password) async {
    final result = await _firebaseAuth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    if (result.user == null) {
      throw UserNotFoundException(exception: Exception('User not found'));
    }
    return result.user!;
  }
}
''', const []);
    });

    test('an assertion in an if statement that tests the same '
        'property', () async {
      await expectViolations('''
class Metadata {
  String? title;
}

class TextController {
  String text = '';
}

class Form {
  final _titleController = TextController();

  void fill(Metadata metadata) {
    if (metadata.title != null) _titleController.text = metadata.title!;
  }
}
''', const []);
    });

    test('an assertion in a collection if that tests the same '
        'property', () async {
      await expectViolations('''
class Widget {
  const Widget();
}

class MenuAction extends Widget {
  const MenuAction({required this.label, required this.onPressed});

  final String label;
  final void Function() onPressed;
}

class Detail extends Widget {
  const Detail({this.onAddToListPressed});

  final void Function()? onAddToListPressed;
}

abstract class State<T extends Widget> {
  State(this.widget);

  final T widget;
}

class DetailState extends State<Detail> {
  DetailState(super.widget);

  List<Widget> actions() => [
    const MenuAction(label: 'Share', onPressed: share),
    if (widget.onAddToListPressed != null)
      MenuAction(
        label: 'Add to list',
        onPressed: widget.onAddToListPressed!,
      ),
  ];
}

void share() {}
''', const []);
    });
  });

  group('avoid_non_null_assertion in the analyzer host does not report '
      'an assertion on a tested expression', () {
    test('in the then-part of an if statement that tests it '
        'against null', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

String plain(Node node) {
  if (node.label != null) {
    return node.label!;
  }
  return '';
}

String nullFirst(Node node) {
  if (null != node.label) return node.label!;
  return '';
}

String inAChain(Node node, bool loud) {
  if (loud && node.label != null && node.next != null) {
    return node.label! + node.next!.toString();
  }
  return '';
}
''', const []);
    });

    test('in the then-part of a collection if, and of an if-case '
        'whose when clause tests it', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

List<String> labels(Node node) => [if (node.label != null) node.label!];

Map<String, Node> links(Node node) => {
  if (node.next != null && node.label != null) node.label!: node.next!,
};

String whenLabelled(Node node, Object? value) {
  if (value case int() when node.label != null) return node.label!;
  return '';
}
''', const []);
    });

    test('in the else-part of an if that tests it for null', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

String plain(Node node) {
  if (node.label == null) {
    return '';
  } else {
    return node.label!;
  }
}

String inAChain(Node node, bool quiet) {
  if (quiet || null == node.label) {
    return '';
  } else {
    return node.label!;
  }
}

List<String> labels(Node node) => [if (node.label == null) '' else node.label!];
''', const []);
    });

    test('after an earlier if in the same block that always leaves '
        'when it is null', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

String afterReturn(Node node) {
  if (node.label == null) return '';
  return node.label!;
}

String afterThrow(Node node) {
  if (null == node.label) throw Exception('No label');
  return node.label!;
}

String afterRethrow(Node node) {
  try {
    return node.toString();
  } on Exception {
    if (node.label == null) rethrow;
    return node.label!;
  }
}

List<String> afterContinue(List<Node> nodes) {
  final labels = <String>[];
  for (final node in nodes) {
    if (node.label == null) continue;
    labels.add(node.label!);
  }
  return labels;
}

String afterBreak(List<Node> nodes) {
  var all = '';
  for (final node in nodes) {
    if (node.label == null || node.next == null) {
      all = '?';
      break;
    }
    all += node.label! + node.next!.toString();
  }
  return all;
}
''', const []);
    });

    test('after such an if in an enclosing block of the same '
        'function', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

String nested(Node node, bool loud) {
  if (node.label == null) {
    print('No label');
    return '';
  }
  if (loud) {
    for (var i = 0; i < 3; i++) {
      print(node.label!);
    }
  }
  return node.label!;
}
''', const []);
    });

    test('in the right operand of && or of ||, when the left one '
        'tests it', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

bool filled(Node node) => node.label != null && node.label!.isNotEmpty;

bool empty(Node node) => node.label == null || node.label!.isEmpty;

bool inAChain(Node node, bool on) =>
    on && node.label != null && on && (on || node.label!.isEmpty);
''', const []);
    });

    test('in the branch of a conditional expression that the test '
        'leads to', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

String thenBranch(Node node) => node.label != null ? node.label! : '';

String elseBranch(Node node) => node.label == null ? '' : node.label!;
''', const []);
    });

    test('in the body of a while loop that tests it', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

Node last(Node first) {
  var node = first;
  while (node.next != null) {
    node = node.next!;
  }
  return node;
}
''', const []);
    });

    test('written with or without this and parentheses, as an '
        'identifier and as a longer chain', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

String? title;

String ofVariable() => title != null ? title! : '';

class Settings {
  static Node? root;
}

Node ofStatic() => Settings.root != null ? Settings.root! : Node();

class Box {
  Box(this.node);

  final Node node;
  String? name;

  String withThis() => this.name != null ? name! : '';

  String withoutThis() => name != null ? this.name! : '';

  String inParentheses() => (name) != null ? (this.name)! : '';

  String longer(Box box) => box.node.label != null ? (box.node).label! : '';
}

class Holder<T extends Object> {
  T? value;

  T held(T otherwise) => this.value != null ? value! : otherwise;
}
''', const []);
    });

    test('a bare this, in an extension on a nullable type, under each '
        'form of guard', () async {
      await expectViolations('''
extension StringNullableX on String? {
  bool get isNullOrEmpty => this == null || this!.isEmpty;

  bool get isPresent => this != null && this!.isNotEmpty;

  int get thenPart {
    if (this != null) return this!.length;
    return 0;
  }

  int get elsePart {
    if (null == this) {
      return 0;
    } else {
      return this!.length;
    }
  }

  int get afterAnEarlyExit {
    if (this == null) return 0;
    return this!.length;
  }

  String get orEmpty => this != null ? this! : '';

  String get orBlank => this == null ? '' : (this)!;

  List<String> get asList => [if (this != null) this!];

  Future<int> awaitBeforeTheTest(Future<void> pause) async {
    await pause;
    if (this == null) return 0;
    return this!.length;
  }

  int Function() testInTheClosure() => () => this != null ? this!.length : 0;
}
''', const []);
    });
  });

  group('avoid_non_null_assertion in the analyzer host reports an '
      'assertion that is not guarded:', () {
    test('after a null test of another expression, or of a part of '
        'its chain only', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String otherProperty(Node node) {
  if (node.next != null) return node.label!;
  return '';
}

String otherTarget(Node node, Node other) {
  if (other.label != null) return node.label!;
  return '';
}

String partOfTheChain(Node node) {
  if (node.next != null) return node.next!.label!;
  return '';
}
''',
        [at(7, 43), at(12, 45), at(17, 49)],
      );
    });

    test('on a bare this after a null test of something else, and on '
        'something else after a null test of this', () async {
      await expectViolations(
        '''
extension StringNullableX on String? {
  String other(String? text) => text != null ? this! : '';

  String unguarded() => this!;
}

class Box {
  String? name;

  String tested() => this != null ? name! : '';
}
''',
        [at(2, 52), at(4, 29), at(10, 41)],
      );
    });

    test('in the part of an if that the test does not lead to, and '
        'after the if', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String elseOfNotNull(Node node) {
  if (node.label != null) {
    return '';
  } else {
    return node.label!;
  }
}

String thenOfNull(Node node) {
  if (node.label == null) return node.label!;
  return '';
}

String afterTheIf(Node node) {
  if (node.label != null) print('Labelled');
  return node.label!;
}

List<String> labels(Node node) => [
  if (node.label != null) '' else node.label!,
];
''',
        [at(10, 22), at(15, 44), at(21, 20), at(25, 45)],
      );
    });

    test('under a condition that the test is only one way to meet', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String orInThen(Node node, bool loud) {
  if (loud || node.label != null) return node.label!;
  return '';
}

String andInElse(Node node, bool quiet) {
  if (quiet && node.label == null) {
    return '';
  } else {
    return node.label!;
  }
}

String inside(Node node, bool loud) {
  if ((loud || node.label != null) && loud) return node.label!;
  return '';
}

String negated(Node node) {
  if (!(node.label == null)) return node.label!;
  return '';
}
''',
        [at(7, 52), at(15, 22), at(20, 62), at(25, 47)],
      );
    });

    test('in an if-case that matches the test as a value, and '
        'after or in the else-part of one with a when clause', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String matched(Node node) {
  if (node.label != null case true) return node.label!;
  return '';
}

String elseOfWhen(Node node, Object? value) {
  if (value case int() when node.label == null) {
    return '';
  } else {
    return node.label!;
  }
}

String afterWhen(Node node, Object? value) {
  if (value case int() when node.label == null) return '';
  return node.label!;
}
''',
        [at(7, 54), at(15, 22), at(21, 20)],
      );
    });

    test('after an earlier if that does not always leave, has an '
        'else-part or does not stand in a block around it', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String noExit(Node node) {
  if (node.label == null) print('No label');
  return node.label!;
}

String exitNotLast(Node node, bool loud) {
  if (node.label == null) {
    if (loud) return '';
  }
  return node.label!;
}

String withElse(Node node) {
  if (node.label == null) {
    return '';
  } else {
    print('Labelled');
  }
  return node.label!;
}

String inAnotherBlock(Node node, bool loud) {
  if (loud) {
    if (node.label == null) return '';
  }
  return node.label!;
}

String beforeTheIf(Node node) {
  final label = node.label!;
  if (node.label == null) return '';
  return label;
}

String neverCall(Node node) {
  if (node.label == null) fail();
  return node.label!;
}

String inASwitchCase(Node node, int kind) {
  switch (kind) {
    case 0:
      if (node.label == null) return '';
      return node.label!;
  }
  return '';
}

Never fail() => throw Exception('No label');
''',
        [
          at(8, 20),
          at(15, 20),
          at(24, 20),
          at(31, 20),
          at(35, 27),
          at(42, 20),
          at(49, 24),
        ],
      );
    });

    test('in the left operand of && or of ||, and in the right '
        'operand of the other of the two', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

bool before(Node node) => node.label!.isEmpty && node.label != null;

bool orOfNotNull(Node node) => node.label != null || node.label!.isEmpty;

bool andOfNull(Node node) => node.label == null && node.label!.isEmpty;
''',
        [at(6, 37), at(8, 64), at(10, 62)],
      );
    });

    test('in the other branch of a conditional expression', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String elseOfNotNull(Node node) => node.label != null ? '' : node.label!;

String thenOfNull(Node node) => node.label == null ? node.label! : '';
''',
        [at(6, 72), at(8, 64)],
      );
    });

    test('in a do loop or a for loop with the test as its '
        'condition, and after a while loop', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

Node doLoop(Node first) {
  var node = first;
  do {
    node = node.next!;
  } while (node.next != null);
  return node;
}

Node forLoop(Node first) {
  var node = first;
  for (; node.next != null; node = node.next!) {
    print(node.next!);
  }
  return node;
}

Node afterWhile(Node node) {
  while (node.next != null) {
    print(node);
  }
  return node.next!;
}
''',
        [at(9, 21), at(16, 45), at(17, 20), at(26, 19)],
      );
    });

    test('after an assert', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String asserted(Node node) {
  assert(node.label != null, 'A node has a label.');
  return node.label!;
}
''',
        [at(8, 20)],
      );
    });

    test('on a call, a lookup, a null-aware access or a chain with '
        'an assertion in it', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

class Registry {
  Node? first;
  Map<String, Node> byName = {};

  Node? find() => null;
}

Node call(Registry registry) =>
    registry.find() != null ? registry.find()! : Node();

Node lookup(Registry registry) =>
    registry.byName['a'] != null ? registry.byName['a']! : Node();

String? nullAware(Registry? registry) =>
    registry?.first != null ? registry?.first!.label : '';

String assertionInside(Registry registry) =>
    registry.first != null && registry.first!.label != null
    ? registry.first!.label!
    : '';
''',
        [at(14, 46), at(17, 56), at(20, 46), at(24, 28)],
      );
    });

    test('when the same words name another variable', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

class Box {
  String? name;

  String parameter(String? name) => this.name != null ? name! : '';

  String shadowed(Node node, Node other) {
    if (node.label != null) {
      final node = other;
      return node.label!;
    }
    return '';
  }
}
''',
        [at(9, 61), at(14, 24)],
      );
    });

    test('as a null-assert pattern', () async {
      await expectViolations(
        r'''
int pattern((int?, int) pair) {
  if (pair.$1 != null) {
    final (left!, right) = pair;
    return left + right + pair.$1!;
  }
  return 0;
}
''',
        [at(3, 16)],
      );
    });
  });

  group('avoid_non_null_assertion in the analyzer host reports a '
      'guarded assertion when, after the test,', () {
    test('the expression or a part of it is assigned', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String itself(Node node) {
  if (node.label != null) {
    node.label = null;
    return node.label!;
  }
  return '';
}

String part(Node node, Node other) {
  if (node.label == null) return '';
  node = other;
  return node.label!;
}

Node compound(Node node, Node other) {
  if (node.next == null) return other;
  node.next ??= other;
  return node.next!;
}

String cascade(Node node) {
  if (node.label == null) return '';
  node
    ..next = null
    ..label = null;
  return node.label!;
}

String inAClosure(Node node, void Function(void Function()) later) {
  if (node.label == null) return '';
  later(() => node.label = null);
  return node.label!;
}

class Box {
  String? name;

  String withThis() {
    if (name == null) return '';
    this.name = null;
    return name!;
  }
}
''',
        [at(9, 22), at(17, 20), at(23, 19), at(31, 20), at(37, 20), at(46, 16)],
      );
    });

    test('a part of the expression is incremented, or assigned by '
        'a pattern or by a loop', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

class Cursor {
  String? label;

  Cursor operator +(int steps) => this;
}

String incremented(Cursor cursor) {
  if (cursor.label == null) return '';
  cursor++;
  return cursor.label!;
}

String incrementedBefore(Cursor cursor) {
  if (cursor.label == null) return '';
  ++cursor;
  return cursor.label!;
}

String byPattern(Node node, Node other) {
  if (node.label == null) return '';
  (node, _) = (other, 0);
  return node.label!;
}

String byLoop(Node node, List<Node> others) {
  if (node.label == null) return '';
  for (node in others) {
    print(node.label!);
  }
  return node.label!;
}
''',
        [at(15, 22), at(21, 22), at(27, 20), at(33, 21), at(35, 20)],
      );
    });

    test('an await or a yield stands before the assertion', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

Future<void> pause() async {}

Future<bool> ready() async => true;

Future<String> afterAwait(Node node) async {
  if (node.label == null) return '';
  await pause();
  return node.label!;
}

Future<String> inThenPart(Node node) async {
  if (node.label != null) {
    await pause();
    return node.label!;
  }
  return '';
}

Future<String> laterInTheCondition(Node node) async {
  if (node.label != null && await ready()) return node.label!;
  return '';
}

Future<bool> betweenOperands(Node node) async =>
    node.label != null && await ready() && node.label!.isEmpty;

Future<String> awaitFor(Node node, Stream<int> ticks) async {
  if (node.label == null) return '';
  var labels = '';
  await for (final _ in ticks) {
    labels += node.label!;
  }
  return labels;
}

Iterable<String> afterYield(Node node) sync* {
  if (node.label == null) return;
  yield '';
  yield node.label!;
}
''',
        [
          at(13, 20),
          at(19, 22),
          at(25, 61),
          at(30, 54),
          at(36, 25),
          at(44, 19),
        ],
      );
    });

    test('an assignment or an await stands later in a loop that '
        'the assertion is in', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

Future<void> pause() async {}

String assigned(Node node) {
  if (node.next == null) return '';
  var labels = '';
  for (var i = 0; i < 3; i++) {
    labels += node.next!.toString();
    node = node.next!;
  }
  return labels;
}

Future<void> awaited(Node node) async {
  if (node.label == null) return;
  for (var i = 0; i < 3; i++) {
    print(node.label!);
    await pause();
  }
}
''',
        [at(12, 24), at(13, 21), at(21, 21)],
      );
    });

    test('the assertion stands in a function that is declared '
        'there and runs later', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String Function() closure(Node node) {
  if (node.label == null) return () => '';
  return () => node.label!;
}

List<String> callback(Node node, List<int> numbers) {
  if (node.label != null) {
    return numbers.map((number) => node.label!).toList();
  }
  return [];
}

String localFunction(Node node) {
  if (node.label == null) return '';
  String read() => node.label!;
  return read();
}

String lateVariable(Node node) {
  if (node.label == null) return '';
  late final label = node.label!;
  return label;
}
''',
        [at(8, 26), at(13, 46), at(20, 30), at(26, 32)],
      );
    });

    test('a bare this, when an await or a yield stands between, or the '
        'assertion stands in a function declared after the test', () async {
      await expectViolations(
        '''
extension StringNullableX on String? {
  Future<int> afterAwait(Future<void> pause) async {
    if (this == null) return 0;
    await pause;
    return this!.length;
  }

  Iterable<int> afterYield() sync* {
    if (this == null) return;
    yield 0;
    yield this!.length;
  }

  int Function() closure() {
    if (this == null) return () => 0;
    return () => this!.length;
  }
}
''',
        [at(5, 16), at(11, 15), at(16, 22)],
      );
    });
  });

  group('avoid_non_null_assertion in the analyzer host does not report '
      'a guarded assertion when', () {
    test('something else is assigned, or the assignment stands '
        'before the test, takes the assertion or is not on the '
        'way to it', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

String another(Node node, Node other) {
  if (node.label == null) return '';
  node.next = other;
  other.label = null;
  var label = '';
  label = node.label!;
  return label;
}

String before(Node node, Node other) {
  node = other;
  node.label = null;
  if (node.label == null) return '';
  return node.label!;
}

String ofItsProperty(Node node) {
  if (node.next == null) return '';
  node.next!.label = null;
  return node.next!.toString();
}

String whereItLeaves(Node node) {
  if (node.label == null) {
    node.label = '';
    return '';
  }
  return node.label!;
}

String inTheOtherPart(Node node) {
  if (node.label == null) {
    node.label = '';
  } else {
    return node.label!;
  }
  return '';
}
''', const []);
    });

    test('the await stands before the test, takes the assertion or '
        'is not on the way to it, and a yield takes the '
        'assertion', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

Future<void> pause() async {}

Future<bool> ready() async => true;

Future<void> send(String label) async {}

Future<String> before(Node node) async {
  await pause();
  if (node.label == null) return '';
  return node.label!;
}

Future<String> earlierInTheCondition(Node node) async {
  if (await ready() && node.label != null) return node.label!;
  return '';
}

Future<void> around(Node node) async {
  if (node.label == null) return;
  await send(node.label!);
}

Future<String> whereItLeaves(Node node) async {
  if (node.label == null) {
    await pause();
    return '';
  }
  return node.label!;
}

Iterable<String> yielded(Node node) sync* {
  if (node.label == null) return;
  yield node.label!;
}
''', const []);
    });

    test('the test stands in the same function as the assertion, '
        'or the function declared after the test does not hold '
        'it', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

String Function() closure(Node node) => () {
  if (node.label == null) return '';
  return node.label!;
};

List<String> callback(Node node, List<int> numbers) =>
    numbers.map((number) => node.label != null ? node.label! : '').toList();

String localFunction(Node node) {
  String read() => node.label == null ? '' : node.label!;
  return read();
}

String closureBetween(Node node, void Function(void Function()) later) {
  if (node.label == null) return '';
  later(() => print('Later'));
  return node.label!;
}
''', const []);
    });

    test('a loop that assigns or awaits takes the assertion before '
        'its first round', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

class Feed {
  List<Node>? nodes;
  Stream<Node>? updates;
}

Future<void> pause() async {}

Future<void> each(Feed feed) async {
  if (feed.nodes == null) return;
  for (final node in feed.nodes!) {
    await pause();
    print(node);
  }
}

Future<void> listen(Feed feed) async {
  if (feed.updates == null) return;
  await for (final node in feed.updates!) {
    print(node);
  }
}

String firstRound(Node node, Node other) {
  if (node.label == null) return '';
  for (var label = node.label!; label.isNotEmpty; node = other) {
    print(label);
  }
  return '';
}
''', const []);
    });

    test('another function is called between the test and the '
        'assertion', () async {
      await expectViolations('''
class Node {
  Node? next;
  String? label;
}

void reset(Node node) => node.label = null;

String called(Node node) {
  if (node.label == null) return '';
  reset(node);
  return node.label!;
}
''', const []);
    });
  });

  group('avoid_non_null_assertion in the analyzer host with '
      'allow_guarded', () {
    test('false, reports every assertion, guarded or not', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String early(Node node) {
  if (node.label == null) return '';
  return node.label!;
}

String conditional(Node node) => node.label != null ? node.label! : '';

bool operand(Node node) => node.label != null && node.label!.isEmpty;

String unguarded(Node node) => node.label!;
''',
        [at(8, 20), at(11, 65), at(13, 60), at(15, 42)],
        parameters: {'allow_guarded': false},
      );
    });

    test('true, reports as it does by default', () async {
      await expectViolations(
        '''
class Node {
  Node? next;
  String? label;
}

String early(Node node) {
  if (node.label == null) return '';
  return node.label!;
}

String conditional(Node node) => node.label != null ? node.label! : '';

bool operand(Node node) => node.label != null && node.label!.isEmpty;

String unguarded(Node node) => node.label!;
''',
        [at(15, 42)],
        parameters: {'allow_guarded': true},
      );
    });
  });
}
