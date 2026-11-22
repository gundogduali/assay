import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `no_placeholder_implementation`. They state the
/// same places as the own-harness tests in
/// `no_placeholder_implementation_test.dart`; the two files are kept in step.
void main() {
  const rule = NoPlaceholderImplementation();

  /// The mock SDK of the analyzer host has no `UnimplementedError`. This is
  /// the declaration of the real `dart:core`, added to the mock one.
  const unimplementedError = '''
class UnimplementedError extends Error implements UnsupportedError {
  final String? message;

  UnimplementedError([this.message]);
}
''';

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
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
    against: const ResolvedAgainst(coreDeclarations: unimplementedError),
  );

  const thrown = 'throw UnimplementedError()';

  group('no_placeholder_implementation reports in the analyzer host', () {
    test('an expression body that throws UnimplementedError, with the '
        'message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int parse(String text) => throw UnimplementedError();
''',
          [at(1, 27, thrown)],
        );

        final diagnostic = host.result.diagnostics.single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      }, against: const ResolvedAgainst(coreDeclarations: unimplementedError));
    });

    test('a block body whose only statement throws UnimplementedError, '
        'whatever its message and the comments beside it', () async {
      await expectViolations(
        '''
int parse(String text) {
  throw UnimplementedError('parse is not written yet');
}

int count(String text) {
  // TODO: count the words.
  throw UnimplementedError();
}
''',
        [
          at(2, 3, "throw UnimplementedError('parse is not written yet')"),
          at(7, 3, thrown),
        ],
      );
    });

    test('the body of a constructor, a getter, a setter, a method, a local '
        'function and a function expression alike', () async {
      await expectViolations(
        '''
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
''',
        [
          at(3, 5, thrown),
          at(6, 19, thrown),
          at(8, 26, thrown),
          at(11, 5, thrown),
          at(16, 18, thrown),
          at(17, 38, thrown),
        ],
      );
    });

    test('an override that a fake or an interface stub leaves '
        'unwritten', () async {
      await expectViolations(
        '''
abstract class Repository {
  int load();
}

class FakeRepository implements Repository {
  @override
  int load() => throw UnimplementedError();
}
''',
        [at(7, 17, thrown)],
      );
    });

    test('a body that holds only a marker comment, at its first marker '
        'comment', () async {
      await expectViolations(
        '''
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
''',
        [
          at(2, 3, '// TODO: write the record.'),
          at(6, 3, '// FIXME'),
          at(10, 3, '/* TODO(ali): call the server */'),
          at(15, 5, '// TODO: warm up.'),
          at(20, 5, '// TODO: drop the entries.'),
          at(26, 3, '// TODO: open the page.'),
        ],
      );
    });

    test('the markers of the rule parameter markers in place of TODO and '
        'FIXME', () async {
      await expectViolations(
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
        [
          at(2, 3, '// HACK: skipped for the demo.'),
          at(6, 3, '// This is not written yet.'),
        ],
        parameters: {
          'markers': ['HACK', 'not written'],
        },
      );
    });

    test('a body that throws UnimplementedError when the rule parameter '
        'markers is empty, and no marker comment then', () async {
      await expectViolations(
        '''
int parse(String text) => throw UnimplementedError();

void save() {
  // TODO: write the record.
}
''',
        [at(1, 27, thrown)],
        parameters: {'markers': <String>[]},
      );
    });
  });

  group('no_placeholder_implementation does not report in the analyzer '
      'host', () {
    test('an abstract member or an external function, which have no '
        'body', () async {
      await expectViolations('''
abstract class Shape {
  // TODO: say which unit the area is in.
  int get area;

  void draw();
}

external int nativeCount();
''', const []);
    });

    test('a body that is empty, or holds only a comment without a '
        'marker', () async {
      await expectViolations('''
class Listener {
  Listener();

  Listener.silent() {}

  void onEvent(Object event) {}

  void onDone() {
    // Nothing to release here.
  }
}

final void Function() noOp = () {};
''', const []);
    });

    test('a marker comment beside real code', () async {
      await expectViolations('''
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
''', const []);
    });

    test('a marker comment beside a statement that only returns', () async {
      await expectViolations('''
String? name() {
  // TODO: read the name.
  return null;
}

void reset() {
  // FIXME: clear the fields.
  return;
}
''', const []);
    });

    test('a marker comment outside the body', () async {
      await expectViolations('''
// TODO: move this to another file.
void save() {}

void load() {} // FIXME: never called.

void sync() /* TODO: find a better name */ {}
''', const []);
    });

    test('a marker inside a longer word or in another case', () async {
      await expectViolations('''
void save() {
  // Nothing todo here.
}

void load() {
  // See the TODOS file.
}

void sync() {
  // The AUTODOC_FIXMES are generated.
}
''', const []);
    });

    test('a body that throws another error', () async {
      await expectViolations('''
int parse(String text) => throw UnsupportedError('Parsing is not offered.');

int count(String text) {
  throw FormatException();
}
''', const []);
    });

    test('a throw of UnimplementedError beside real code, or outside a '
        'body', () async {
      await expectViolations('''
int parse(String text) {
  if (text.isEmpty) return 0;
  throw UnimplementedError('Only the empty text is parsed so far.');
}

int count(Object value) => switch (value) {
  String() => 1,
  _ => throw UnimplementedError(),
};

final int later = throw UnimplementedError();
''', const []);
    });

    test('a throw of a class of the same name that is not the one of the '
        'SDK', () async {
      await expectViolations('''
class UnimplementedError {}

int parse(String text) => throw UnimplementedError();
''', const []);
    });

    test('a block that is not the body of a function, or the body of a '
        'class, with only a marker comment', () async {
      await expectViolations('''
void run(bool ready) {
  if (ready) {
    // TODO: start.
  }
}

class Settings {
  // TODO: add the fields.
}
''', const []);
    });
  });
}
