import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `unused_type_parameter`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = UnusedTypeParameter();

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

  group('unused_type_parameter in the analyzer host', () {
    test('a type parameter nothing uses, with the message and the '
        'how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
void log<T>(Object message) => print(message);
''',
          [at(1, 10, 'T')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a used type parameter or an override', () async {
      await expectViolations('''
T? read<T>() => null;

abstract class Handler {
  void handle<T>(Object event);
}

class Printer implements Handler {
  @override
  void handle<T>(Object event) => print(event);
}
''', []);
    });
  });
}
