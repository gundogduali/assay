import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `unencodable_value_in_to_json`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = UnencodableValueInToJson();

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

  group('unencodable_value_in_to_json in the analyzer host', () {
    test('a Duration in the map a toJson returns, with the message and '
        'the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
class Event {
  Event(this.took);

  final Duration took;

  Map<String, Object?> toJson() => {'took': took};
}
''',
          [at(6, 45, 'took')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for values that JSON holds, or a map of another '
        'method', () async {
      await expectViolations(r'''
class Event {
  Event(this.took);

  final Duration took;

  Map<String, Object?> toJson() => {'took': '$took'};

  Map<String, Object?> toMap() => {'took': took};
}
''', []);
    });
  });
}
