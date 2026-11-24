import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `accessor_reads_other_field`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = AccessorReadsOtherField();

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

  group('accessor_reads_other_field in the analyzer host', () {
    test('a copied getter that reads the field of another getter, at its name, '
        'with the message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
class Size {
  Size(this._width, this._height);
  final int _width;
  final int _height;

  int get width => _width;
  int get height => _width;
}
''',
          [at(7, 11, 'height')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test(
      'nothing for a field of a name of its own, or a deprecated alias',
      () async {
        await expectViolations('''
class Items {
  final List<int> _list = [];
  int _n = 0;

  List<int> get items => _list;
  int get count => _n;

  @Deprecated('Use count.')
  int get size => _n;
}
''', []);
      },
    );
  });
}
