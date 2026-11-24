import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `ambiguous_if_null_grouping`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = AmbiguousIfNullGrouping();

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

  /// [source] as the fix leaves it, applied at the violation that is [at]
  /// in source order, or `null` where no fix is offered there.
  Future<String?> fixed(String source, {int at = 0}) async {
    String? text;
    await inAnalyzerHost(rule, (host) async {
      text = await host.fixedAt(source, at: at);
    });
    return text;
  }

  group('ambiguous_if_null_grouping in the analyzer host', () {
    test('an operator in the right operand of ??, at the ??, with the message '
        'and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
int run(int? count) => count ?? 0 + 1;
''',
          [at(1, 24, 'count ?? 0 + 1')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a chain of ?? or an operand in parentheses', () async {
      await expectViolations('''
void run(int? a, int? b, int c) {
  print(a ?? b ?? c);
  print(a ?? (c + 1));
}
''', []);
    });

    test('the fix writes the parentheses of the grouping in effect', () async {
      expect(
        await fixed('''
List<int> run(List<int>? cached) => cached ?? <int>[]..add(1);
'''),
        '''
List<int> run(List<int>? cached) => (cached ?? <int>[])..add(1);
''',
      );
    });
  });
}
