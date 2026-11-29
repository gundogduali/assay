import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = AvoidNonNullAssertion();

  Matcher reportedAt(int line, int column) => isViolationOf(
    'avoid_non_null_assertion',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + 1,
    ),
  );

  group('avoid_non_null_assertion declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'avoid_non_null_assertion');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter allow_guarded, true by default', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'allow_guarded'],
      );

      final allowGuarded = rule.parameterSchema.find('allow_guarded');
      expect(allowGuarded, isA<BoolRuleParameter>());
      expect(allowGuarded?.defaultValue, isTrue);
    });

    test('a message and a how-to-fix text of one line each', () {
      expect(rule.message, isNotEmpty);
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNotEmpty);
      expect(rule.howToFix, isNot(contains('\n')));
    });
  });

  group('avoid_non_null_assertion reports', () {
    test('a null assertion on a variable', () async {
      final violations = await violationsOf(rule, '''
int length(String? text) {
  return text!.length;
}
''');

      expect(violations, [reportedAt(2, 14)]);
    });

    test('the operator itself, with the message and the how-to-fix '
        'text of the rule', () async {
      final violations = await violationsOf(rule, '''
String same(String? text) => text!;
''');

      expect(violations, [reportedAt(1, 34)]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a null assertion before an index, a call and a cascade', () async {
      final violations = await violationsOf(rule, '''
int first(List<int>? numbers) => numbers![0];

int run(int Function()? callback) => callback!();

void fill(List<int>? numbers) {
  numbers!..add(1);
}
''');

      expect(violations, [
        reportedAt(1, 41),
        reportedAt(3, 46),
        reportedAt(6, 10),
      ]);
    });

    test('a null assertion on the result of a call or a lookup', () async {
      final violations = await violationsOf(rule, '''
int parsed(String text) => int.tryParse(text)!;

int looked(Map<String, int> ages) => ages['ada']!;
''');

      expect(violations, [reportedAt(1, 46), reportedAt(3, 49)]);
    });

    test('each null assertion of a chain, in source order', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
}

Node third(Node? node) => node!.next!.next!;
''');

      expect(violations, [
        reportedAt(5, 31),
        reportedAt(5, 37),
        reportedAt(5, 43),
      ]);
    });

    test('a null assertion on the target of an assignment', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
}

void cut(Node? node) {
  node!.next = null;
}
''');

      expect(violations, [reportedAt(6, 7)]);
    });

    test('a null-assert pattern in a switch, an if-case and a '
        'declaration', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(2, 16),
        reportedAt(6, 28),
        reportedAt(13, 14),
      ]);
    });
  });

  group('avoid_non_null_assertion does not report', () {
    test('logical negation', () async {
      final violations = await violationsOf(rule, '''
bool not(bool flag) => !flag;

bool notEmpty(String text) => !text.isEmpty;
''');

      expect(violations, isEmpty);
    });

    test('the not-equal operator', () async {
      final violations = await violationsOf(rule, '''
bool differ(int? left, int? right) => left != right;

bool present(int? value) => value != null;
''');

      expect(violations, isEmpty);
    });

    test('the negated type test', () async {
      final violations = await violationsOf(rule, '''
bool notText(Object? value) => value is! String;
''');

      expect(violations, isEmpty);
    });

    test('null-aware operators and the null-check pattern', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('an exclamation mark in a string or a comment', () async {
      final violations = await violationsOf(rule, r'''
// Careful! This comment is not code.

/// Greets loudly!
String greeting(String name) => 'Hello, $name!';
''');

      expect(violations, isEmpty);
    });
  });

  group('avoid_non_null_assertion does not report what a real project '
      'met as false positives:', () {
    test('an assertion after an early exit on the same property', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('an assertion in an if statement that tests the same '
        'property', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('an assertion in a collection if that tests the same '
        'property', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });
  });

  group('avoid_non_null_assertion does not report an assertion on a '
      'tested expression', () {
    test('in the then-part of an if statement that tests it '
        'against null', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('in the then-part of a collection if, and of an if-case '
        'whose when clause tests it', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('in the else-part of an if that tests it for null', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('after an earlier if in the same block that always leaves '
        'when it is null', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('after such an if in an enclosing block of the same '
        'function', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('in the right operand of && or of ||, when the left one '
        'tests it', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
  String? label;
}

bool filled(Node node) => node.label != null && node.label!.isNotEmpty;

bool empty(Node node) => node.label == null || node.label!.isEmpty;

bool inAChain(Node node, bool on) =>
    on && node.label != null && on && (on || node.label!.isEmpty);
''');

      expect(violations, isEmpty);
    });

    test('in the branch of a conditional expression that the test '
        'leads to', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
  String? label;
}

String thenBranch(Node node) => node.label != null ? node.label! : '';

String elseBranch(Node node) => node.label == null ? '' : node.label!;
''');

      expect(violations, isEmpty);
    });

    test('in the body of a while loop that tests it', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('written with or without this and parentheses, as an '
        'identifier and as a longer chain', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a bare this, in an extension on a nullable type, under each '
        'form of guard', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });
  });

  group('avoid_non_null_assertion reports an assertion that is not '
      'guarded:', () {
    test('after a null test of another expression, or of a part of '
        'its chain only', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(7, 43),
        reportedAt(12, 45),
        reportedAt(17, 49),
      ]);
    });

    test('on a bare this after a null test of something else, and on '
        'something else after a null test of this', () async {
      final violations = await violationsOf(rule, '''
extension StringNullableX on String? {
  String other(String? text) => text != null ? this! : '';

  String unguarded() => this!;
}

class Box {
  String? name;

  String tested() => this != null ? name! : '';
}
''');

      expect(violations, [
        reportedAt(2, 52),
        reportedAt(4, 29),
        reportedAt(10, 41),
      ]);
    });

    test('in the part of an if that the test does not lead to, and '
        'after the if', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(10, 22),
        reportedAt(15, 44),
        reportedAt(21, 20),
        reportedAt(25, 45),
      ]);
    });

    test('under a condition that the test is only one way to meet', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(7, 52),
        reportedAt(15, 22),
        reportedAt(20, 62),
        reportedAt(25, 47),
      ]);
    });

    test('in an if-case that matches the test as a value, and '
        'after or in the else-part of one with a when clause', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(7, 54),
        reportedAt(15, 22),
        reportedAt(21, 20),
      ]);
    });

    test('after an earlier if that does not always leave, has an '
        'else-part or does not stand in a block around it', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(8, 20),
        reportedAt(15, 20),
        reportedAt(24, 20),
        reportedAt(31, 20),
        reportedAt(35, 27),
        reportedAt(42, 20),
        reportedAt(49, 24),
      ]);
    });

    test('in the left operand of && or of ||, and in the right '
        'operand of the other of the two', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
  String? label;
}

bool before(Node node) => node.label!.isEmpty && node.label != null;

bool orOfNotNull(Node node) => node.label != null || node.label!.isEmpty;

bool andOfNull(Node node) => node.label == null && node.label!.isEmpty;
''');

      expect(violations, [
        reportedAt(6, 37),
        reportedAt(8, 64),
        reportedAt(10, 62),
      ]);
    });

    test('in the other branch of a conditional expression', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
  String? label;
}

String elseOfNotNull(Node node) => node.label != null ? '' : node.label!;

String thenOfNull(Node node) => node.label == null ? node.label! : '';
''');

      expect(violations, [reportedAt(6, 72), reportedAt(8, 64)]);
    });

    test('in a do loop or a for loop with the test as its '
        'condition, and after a while loop', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(9, 21),
        reportedAt(16, 45),
        reportedAt(17, 20),
        reportedAt(26, 19),
      ]);
    });

    test('after an assert', () async {
      final violations = await violationsOf(rule, '''
class Node {
  Node? next;
  String? label;
}

String asserted(Node node) {
  assert(node.label != null, 'A node has a label.');
  return node.label!;
}
''');

      expect(violations, [reportedAt(8, 20)]);
    });

    test('on a call, a lookup, a null-aware access or a chain with '
        'an assertion in it', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(14, 46),
        reportedAt(17, 56),
        reportedAt(20, 46),
        reportedAt(24, 28),
      ]);
    });

    test('when the same words name another variable', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [reportedAt(9, 61), reportedAt(14, 24)]);
    });

    test('as a null-assert pattern', () async {
      final violations = await violationsOf(rule, r'''
int pattern((int?, int) pair) {
  if (pair.$1 != null) {
    final (left!, right) = pair;
    return left + right + pair.$1!;
  }
  return 0;
}
''');

      expect(violations, [reportedAt(3, 16)]);
    });
  });

  group('avoid_non_null_assertion reports a guarded assertion when, '
      'after the test,', () {
    test('the expression or a part of it is assigned', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(9, 22),
        reportedAt(17, 20),
        reportedAt(23, 19),
        reportedAt(31, 20),
        reportedAt(37, 20),
        reportedAt(46, 16),
      ]);
    });

    test('a part of the expression is incremented, or assigned by '
        'a pattern or by a loop', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(15, 22),
        reportedAt(21, 22),
        reportedAt(27, 20),
        reportedAt(33, 21),
        reportedAt(35, 20),
      ]);
    });

    test('an await or a yield stands before the assertion', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(13, 20),
        reportedAt(19, 22),
        reportedAt(25, 61),
        reportedAt(30, 54),
        reportedAt(36, 25),
        reportedAt(44, 19),
      ]);
    });

    test('an assignment or an await stands later in a loop that '
        'the assertion is in', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(12, 24),
        reportedAt(13, 21),
        reportedAt(21, 21),
      ]);
    });

    test('the assertion stands in a function that is declared '
        'there and runs later', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(8, 26),
        reportedAt(13, 46),
        reportedAt(20, 30),
        reportedAt(26, 32),
      ]);
    });

    test('a bare this, when an await or a yield stands between, or the '
        'assertion stands in a function declared after the test', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, [
        reportedAt(5, 16),
        reportedAt(11, 15),
        reportedAt(16, 22),
      ]);
    });
  });

  group('avoid_non_null_assertion does not report a guarded assertion '
      'when', () {
    test('something else is assigned, or the assignment stands '
        'before the test, takes the assertion or is not on the '
        'way to it', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('the await stands before the test, takes the assertion or '
        'is not on the way to it, and a yield takes the '
        'assertion', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('the test stands in the same function as the assertion, '
        'or the function declared after the test does not hold '
        'it', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('a loop that assigns or awaits takes the assertion before '
        'its first round', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });

    test('another function is called between the test and the '
        'assertion', () async {
      final violations = await violationsOf(rule, '''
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
''');

      expect(violations, isEmpty);
    });
  });

  group('avoid_non_null_assertion with allow_guarded', () {
    test('false, reports every assertion, guarded or not', () async {
      final violations = await violationsOf(
        rule,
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
        parameters: {'allow_guarded': false},
      );

      expect(violations, [
        reportedAt(8, 20),
        reportedAt(11, 65),
        reportedAt(13, 60),
        reportedAt(15, 42),
      ]);
    });

    test('true, reports as it does by default', () async {
      final violations = await violationsOf(
        rule,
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
        parameters: {'allow_guarded': true},
      );

      expect(violations, [reportedAt(15, 42)]);
    });
  });
}
