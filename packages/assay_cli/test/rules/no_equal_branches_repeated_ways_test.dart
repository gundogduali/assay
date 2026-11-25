import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

/// The two shapes of `no_equal_branches` beside its identical branches and
/// its repeated conditions of one chain: an `if` whose branch repeats what
/// follows it, and an inner `if` that repeats an enclosing condition.
void main() {
  const rule = NoEqualBranches();

  /// A violation that covers the [occurrence] of [text] in [source].
  Matcher reportedAt(String source, String text, {int occurrence = 0}) =>
      isViolationOf(
        'no_equal_branches',
        rangeOfText(source, text, occurrence: occurrence),
      );

  Future<List<ResultViolation>> violationsIn(String source) =>
      violationsOf(rule, source);

  group('no_equal_branches declares', () {
    test('a message and a how-to-fix text of one line each for each of the '
        'two shapes', () {
      for (final text in [
        NoEqualBranches.repeatsWhatFollowsMessage,
        NoEqualBranches.repeatsWhatFollowsHowToFix,
        NoEqualBranches.innerRepeatMessage,
        NoEqualBranches.innerRepeatHowToFix,
      ]) {
        expect(text, isNot(contains('\n')));
      }
    });
  });

  group('no_equal_branches reports an if whose branch repeats what follows '
      'it', () {
    test('a return, at the head of the if, with the message and the '
        'how-to-fix text of the shape', () async {
      const source = '''
int pick(bool ready, int value) {
  if (ready) return value;
  return value;
}
''';
      final violations = await violationsIn(source);

      expect(violations, [reportedAt(source, 'if (ready)')]);
      expect(
        violations.single.message,
        NoEqualBranches.repeatsWhatFollowsMessage,
      );
      expect(
        violations.single.howToFix,
        NoEqualBranches.repeatsWhatFollowsHowToFix,
      );
    });

    test('a block of statements that ends in a throw, and a continue in a '
        'loop', () async {
      const source = '''
void check(List<int> values, bool strict) {
  for (final value in values) {
    if (value < 0) continue;
    continue;
  }
  if (strict) {
    print('failed');
    throw StateError('bad');
  }
  print('failed');
  throw StateError('bad');
}
''';

      expect(await violationsIn(source), [
        reportedAt(source, 'if (value < 0)'),
        reportedAt(source, 'if (strict)'),
      ]);
    });
  });

  group('no_equal_branches does not report an if with no else', () {
    test('whose branch does not leave, or differs from what follows, or '
        'whose block ends before the branch is repeated', () async {
      final violations = await violationsIn('''
int pick(bool ready, int value, int other) {
  if (ready) print(value);
  print(value);
  if (ready) return value;
  return other;
}

void finish(bool ready) {
  print('start');
  if (ready) {
    print('a');
    return;
  }
  return;
}

int last(bool ready, int value) {
  if (ready) return value;
  return value + 0;
}
''');

      expect(violations, isEmpty);
    });

    test('whose branch reads a variable it declares, or tests a type that '
        'changes what a name means', () async {
      final violations = await violationsIn('''
extension on Object {
  String get label => 'object';
}

extension on int {
  String get label => 'int';
}

String describe(Object value) {
  if (value is int) return value.label;
  return value.label;
}

int read(bool ready) {
  if (ready) {
    final x = 1;
    return x;
  }
  final x = 1;
  return x;
}
''');

      expect(violations, isEmpty);
    });

    test('of a case, which declares what its branch reads', () async {
      final violations = await violationsIn('''
int pick(Object value) {
  if (value case final int number) return 0;
  return 0;
}
''');

      expect(violations, isEmpty);
    });
  });

  group('no_equal_branches reports an inner if that repeats an enclosing '
      'condition', () {
    test('of a parameter, at the inner condition, with the message and the '
        'how-to-fix text of the shape', () async {
      const source = '''
void run(bool verbose) {
  if (verbose) {
    print('start');
    if (verbose) print('more');
  }
}
''';
      final violations = await violationsIn(source);

      expect(violations, [reportedAt(source, 'verbose', occurrence: 2)]);
      expect(violations.single.message, NoEqualBranches.innerRepeatMessage);
      expect(violations.single.howToFix, NoEqualBranches.innerRepeatHowToFix);
    });

    test('of a final field and a core member, deeper in a loop, and only '
        'once for two ifs around it', () async {
      const source = '''
class Cart {
  Cart(this.items);

  final List<int> items;

  void show() {
    if (items.isEmpty) {
      for (var index = 0; index < 2; index++) {
        if (items.isEmpty) {
          if (items.isEmpty) print('none');
        }
      }
    }
  }
}
''';

      expect(await violationsIn(source), [
        reportedAt(source, 'items.isEmpty', occurrence: 1),
        reportedAt(source, 'items.isEmpty', occurrence: 2),
      ]);
    });
  });

  group('no_equal_branches does not report an inner if', () {
    test('after a write of what the condition reads', () async {
      final violations = await violationsIn('''
void run(bool verbose, int count) {
  var more = count > 1;
  if (more) {
    more = count > 2;
    if (more) print('more');
  }
  if (verbose) {
    verbose = false;
  }
  if (count > 0) {
    count--;
    if (count > 0) print('left');
  }
}
''');

      expect(violations, isEmpty);
    });

    test('whose condition reads a field that is not final, a getter or a '
        'call, which can change in between', () async {
      final violations = await violationsIn('''
class Loader {
  bool loading = false;
  bool get busy => loading;
  bool ready() => !loading;

  Future<void> load() async {
    if (loading) {
      await Future<void>.delayed(Duration.zero);
      if (loading) print('still');
    }
    if (busy) {
      if (busy) print('busy');
    }
    if (ready()) {
      if (ready()) print('ready');
    }
  }
}
''');

      expect(violations, isEmpty);
    });

    test('whose variable a closure mentions, which may write it while the '
        'code waits, nor one inside a closure that may run later', () async {
      final violations = await violationsIn('''
Future<void> run(Future<void> Function() wait) async {
  var open = true;
  void close() => open = false;
  if (open) {
    await wait();
    if (open) print('open');
  }
  close();
}

void later(bool ready, void Function(void Function()) schedule) {
  if (ready) {
    schedule(() {
      if (ready) print('ready');
    });
  }
}
''');

      expect(violations, isEmpty);
    });

    test('in the else of the if, nor an inner if with a case', () async {
      final violations = await violationsIn('''
void run(bool verbose, Object? value) {
  if (verbose) {
    print('a');
  } else {
    if (verbose) print('b');
  }
  if (value != null) {
    if (value case final int number) print(number);
  }
}
''');

      expect(violations, isEmpty);
    });
  });
}
