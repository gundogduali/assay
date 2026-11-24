import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `default_to_string`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = DefaultToString();

  /// The range of [text], which starts at [line]:[column] and stays on that
  /// line.
  ViolationRange at(int line, int column, String text) => ViolationRange(
    startLine: line,
    startColumn: column,
    endLine: line,
    endColumn: column + text.length,
  );

  /// Asserts that the rule reports [source] at exactly [places].
  Future<void> expectViolations(String source, List<ViolationRange> places) =>
      inAnalyzerHost(rule, (host) => host.assertViolations(source, places));

  group('default_to_string in the analyzer host', () {
    test('toString() of a class that declares none, with the message and '
        'the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
class Order {}

String shown(Order order) => order.toString();
''',
          [at(3, 30, 'order.toString()')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a class with a toString of its own and an abstract '
        'class', () async {
      await expectViolations('''
class Named {
  @override
  String toString() => 'Named';
}

abstract class Shape {}

String shown(Named named, Shape shape) => named.toString() + shape.toString();
''', []);
    });
  });
}
