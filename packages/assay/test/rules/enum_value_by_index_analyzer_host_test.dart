import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `enum_value_by_index`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = EnumValueByIndex();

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

  group('enum_value_by_index in the analyzer host', () {
    test('a value read by an index a function is given, with the message '
        'and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
enum Status { open, closed }

Status of(int stored) => Status.values[stored];
''',
          [at(3, 26, 'Status.values[stored]')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test(
      'nothing for a literal, a loop variable or an index of a value',
      () async {
        await expectViolations('''
enum Status { open, closed }

void run(Status status) {
  print(Status.values[0]);
  for (var i = 0; i < Status.values.length; i++) {
    print(Status.values[i]);
  }
  print(Status.values[(status.index + 1) % Status.values.length]);
}
''', []);
      },
    );
  });
}
