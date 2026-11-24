import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `cast_to_extension_type`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = CastToExtensionType();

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

  group('cast_to_extension_type in the analyzer host', () {
    test('a cast of an int to an extension type, with the message and '
        'the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
extension type Meters(int value) {}

Meters run(int length) => length as Meters;
''',
          [at(3, 27, 'length as Meters')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a cast from an extension type', () async {
      await expectViolations('''
extension type Meters(int value) {}

int run(Meters meters) => meters as int;
''', []);
    });

    test('the fix writes a call of the representation constructor', () async {
      expect(
        await fixed('''
extension type Meters(int value) {}

Meters run(int length) => length as Meters;
'''),
        '''
extension type Meters(int value) {}

Meters run(int length) => Meters(length);
''',
      );
    });
  });
}
