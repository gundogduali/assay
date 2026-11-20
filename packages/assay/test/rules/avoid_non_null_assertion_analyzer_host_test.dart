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

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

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
}
