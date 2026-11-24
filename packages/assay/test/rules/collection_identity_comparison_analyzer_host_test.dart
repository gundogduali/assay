import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `collection_identity_comparison`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = CollectionIdentityComparison();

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

  group('collection_identity_comparison in the analyzer host', () {
    test('two lists compared with ==, with the message and the how-to-fix text '
        'of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
bool same(List<int> a, List<int> b) => a == b;
''',
          [at(1, 40, 'a == b')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test(
      'nothing in operator == or didUpdateWidget, or against a constant',
      () async {
        await expectViolations('''
class Holder {
  Holder(this.items);
  final List<int> items;

  @override
  bool operator ==(Object other) => other is Holder && other.items == items;

  @override
  int get hashCode => 0;

  void didUpdateWidget(Holder old) {
    if (old.items != items) print('changed');
  }

  bool get empty => items == const <int>[];
}
''', []);
      },
    );
  });
}
