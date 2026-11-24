import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `tear_off_in_string`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = TearOffInString();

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

  group('tear_off_in_string in the analyzer host', () {
    test('an interpolated method, with the message and the how-to-fix '
        'text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          r'''
class Cart {
  int total() => 0;

  String get label => 'Total: $total';
}
''',
          [at(4, 32, 'total')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a call and a getter', () async {
      await expectViolations(r'''
class Cart {
  int total() => 0;

  int get size => 0;

  String get label => 'Total: ${total()} $size';
}
''', []);
    });

    test('the fix calls the method, in braces', () async {
      expect(
        await fixed(r'''
class Cart {
  int total() => 0;

  String get label => 'Total: $total';
}
'''),
        r'''
class Cart {
  int total() => 0;

  String get label => 'Total: ${total()}';
}
''',
      );
    });
  });
}
