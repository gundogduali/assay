import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';

void main() {
  const rule = NoPlaceholderImplementation();

  /// A violation that covers [text], which starts at [line]:[column] and
  /// stays on that line.
  Matcher reportedAt(int line, int column, String text) => isViolationOf(
    'no_placeholder_implementation',
    ViolationRange(
      startLine: line,
      startColumn: column,
      endLine: line,
      endColumn: column + text.length,
    ),
  );

  const thrown = 'throw UnimplementedError()';

  group('no_placeholder_implementation declares', () {
    test('that it is a blocking Dart rule', () {
      expect(rule.name, 'no_placeholder_implementation');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
    });

    test('the rule parameter markers, TODO and FIXME by default', () {
      expect(
        rule.parameterSchema.parameters.map((parameter) => parameter.name),
        ['enabled', 'exclude', 'markers'],
      );

      final markers = rule.parameterSchema.find('markers');
      expect(markers, isA<StringListRuleParameter>());
      expect(markers?.defaultValue, ['TODO', 'FIXME']);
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
        'no_placeholder_implementation',
      );
    });
  });

  group('no_placeholder_implementation reports', () {
    test('an expression body that throws UnimplementedError, with the '
        'message and the how-to-fix text of the rule', () async {
      final violations = await violationsOf(rule, '''
int parse(String text) => throw UnimplementedError();
''');

      expect(violations, [reportedAt(1, 27, thrown)]);
      expect(violations.single.message, rule.message);
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('a block body whose only statement throws UnimplementedError, '
        'whatever its message and the comments beside it', () async {
      final violations = await violationsOf(rule, '''
int parse(String text) {
  throw UnimplementedError('parse is not written yet');
}

int count(String text) {
  // TODO: count the words.
  throw UnimplementedError();
}
''');

      expect(violations, [
        reportedAt(
          2,
          3,
          "throw UnimplementedError('parse is not written yet')",
        ),
        reportedAt(7, 3, thrown),
      ]);
    });

    test('the body of a constructor, a getter, a setter, a method, a local '
        'function and a function expression alike', () async {
      final violations = await violationsOf(rule, '''
class Store {
  Store() {
    throw UnimplementedError();
  }

  int get size => throw UnimplementedError();

  set size(int value) => throw UnimplementedError();

  Future<void> save() async {
    throw UnimplementedError();
  }
}

void run() {
  int local() => throw UnimplementedError();
  final int Function() later = () => throw UnimplementedError();
  local();
  later();
}
''');

      expect(violations, [
        reportedAt(3, 5, thrown),
        reportedAt(6, 19, thrown),
        reportedAt(8, 26, thrown),
        reportedAt(11, 5, thrown),
        reportedAt(16, 18, thrown),
        reportedAt(17, 38, thrown),
      ]);
    });

    test('an override that a fake or an interface stub leaves '
        'unwritten', () async {
      final violations = await violationsOf(rule, '''
abstract class Repository {
  int load();
}

class FakeRepository implements Repository {
  @override
  int load() => throw UnimplementedError();
}
''');

      expect(violations, [reportedAt(7, 17, thrown)]);
    });

    test('a body that holds only a marker comment, at its first marker '
        'comment', () async {
      final violations = await violationsOf(rule, '''
void save() {
  // TODO: write the record.
}

void load() {
  // FIXME
}

void sync() {
  /* TODO(ali): call the server */
}

class Cache {
  Cache() {
    // TODO: warm up.
  }

  void clear() {
    // Called when the user signs out.
    // TODO: drop the entries.
    // FIXME: and tell the listeners.
  }
}

final void Function() onTap = () {
  // TODO: open the page.
};
''');

      expect(violations, [
        reportedAt(2, 3, '// TODO: write the record.'),
        reportedAt(6, 3, '// FIXME'),
        reportedAt(10, 3, '/* TODO(ali): call the server */'),
        reportedAt(15, 5, '// TODO: warm up.'),
        reportedAt(20, 5, '// TODO: drop the entries.'),
        reportedAt(26, 3, '// TODO: open the page.'),
      ]);
    });

    test('the markers of the rule parameter markers in place of TODO and '
        'FIXME', () async {
      final violations = await violationsOf(
        rule,
        '''
void save() {
  // HACK: skipped for the demo.
}

void load() {
  // This is not written yet.
}

void sync() {
  // TODO: call the server.
}
''',
        parameters: {
          'markers': ['HACK', 'not written'],
        },
      );

      expect(violations, [
        reportedAt(2, 3, '// HACK: skipped for the demo.'),
        reportedAt(6, 3, '// This is not written yet.'),
      ]);
    });

    test('a body that throws UnimplementedError when the rule parameter '
        'markers is empty, and no marker comment then', () async {
      final violations = await violationsOf(
        rule,
        '''
int parse(String text) => throw UnimplementedError();

void save() {
  // TODO: write the record.
}
''',
        parameters: {'markers': <String>[]},
      );

      expect(violations, [reportedAt(1, 27, thrown)]);
    });
  });

  group('no_placeholder_implementation does not report', () {
    test('an abstract member or an external function, which have no '
        'body', () async {
      final violations = await violationsOf(rule, '''
abstract class Shape {
  // TODO: say which unit the area is in.
  int get area;

  void draw();
}

external int nativeCount();
''');

      expect(violations, isEmpty);
    });

    test('a body that is empty, or holds only a comment without a '
        'marker', () async {
      final violations = await violationsOf(rule, '''
class Listener {
  Listener();

  Listener.silent() {}

  void onEvent(Object event) {}

  void onDone() {
    // Nothing to release here.
  }
}

final void Function() noOp = () {};
''');

      expect(violations, isEmpty);
    });

    test('a marker comment beside real code', () async {
      final violations = await violationsOf(rule, '''
int total(List<int> prices) {
  // TODO: apply the discount.
  var sum = 0;
  for (final price in prices) {
    sum += price;
  }
  return sum;
}

int twice(int value) => value + value; // FIXME: check for overflow.

void log(String line) {
  // TODO: write to a file as well.
  print(line);
}
''');

      expect(violations, isEmpty);
    });

    test('a marker comment beside a statement that only returns', () async {
      final violations = await violationsOf(rule, '''
String? name() {
  // TODO: read the name.
  return null;
}

void reset() {
  // FIXME: clear the fields.
  return;
}
''');

      expect(violations, isEmpty);
    });

    test('a marker comment outside the body', () async {
      final violations = await violationsOf(rule, '''
// TODO: move this to another file.
void save() {}

void load() {} // FIXME: never called.

void sync() /* TODO: find a better name */ {}
''');

      expect(violations, isEmpty);
    });

    test('a marker inside a longer word or in another case', () async {
      final violations = await violationsOf(rule, '''
void save() {
  // Nothing todo here.
}

void load() {
  // See the TODOS file.
}

void sync() {
  // The AUTODOC_FIXMES are generated.
}
''');

      expect(violations, isEmpty);
    });

    test('a body that throws another error', () async {
      final violations = await violationsOf(rule, '''
int parse(String text) => throw UnsupportedError('Parsing is not offered.');

int count(String text) {
  throw FormatException();
}
''');

      expect(violations, isEmpty);
    });

    test('a throw of UnimplementedError beside real code, or outside a '
        'body', () async {
      final violations = await violationsOf(rule, '''
int parse(String text) {
  if (text.isEmpty) return 0;
  throw UnimplementedError('Only the empty text is parsed so far.');
}

int count(Object value) => switch (value) {
  String() => 1,
  _ => throw UnimplementedError(),
};

final int later = throw UnimplementedError();
''');

      expect(violations, isEmpty);
    });

    test('a throw of a class of the same name that is not the one of the '
        'SDK', () async {
      final violations = await violationsOf(rule, '''
class UnimplementedError {}

int parse(String text) => throw UnimplementedError();
''');

      expect(violations, isEmpty);
    });

    test('a block that is not the body of a function, or the body of a '
        'class, with only a marker comment', () async {
      final violations = await violationsOf(rule, '''
void run(bool ready) {
  if (ready) {
    // TODO: start.
  }
}

class Settings {
  // TODO: add the fields.
}
''');

      expect(violations, isEmpty);
    });
  });

  group("no_placeholder_implementation, in assay's engine,", () {
    test('is silenced by a justified suppression directly above the line of '
        'the placeholder, inside the body too', () async {
      final violations = await violationsOf(rule, '''
// The generator fills this body in.
// ignore: assay/no_placeholder_implementation
int parse(String text) => throw UnimplementedError();

void export(String text) {
  // Export ships with the next release.
  // ignore: assay/no_placeholder_implementation
  // TODO: write the export.
}

void save(String text) {
  // TODO: write the record.
}
''');

      expect(violations, [reportedAt(12, 3, '// TODO: write the record.')]);
    });
  });
}
