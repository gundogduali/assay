import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `first_where_without_or_else`: a part of the
/// places of its own-harness tests in the `assay_cli` package.
void main() {
  const rule = FirstWhereWithoutOrElse();

  group('first_where_without_or_else in the analyzer host', () {
    test('a firstWhere of a list without an orElse, with a message and a '
        'how-to-fix text that name the member', () async {
      const source = '''
int firstAbove(List<int> values, int limit) =>
    values.firstWhere((value) => value > limit);
''';
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, 'firstWhere'),
        ]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(
          diagnostic.message,
          "'firstWhere' throws a StateError when no element matches, and "
          "this call gives it no 'orElse'.",
        );
        expect(
          diagnostic.correctionMessage,
          "Use 'firstWhereOrNull' of package:collection and handle null, or "
          "give 'firstWhere' an 'orElse'.",
        );
      });
    });

    test('nothing for a lookup with an orElse, or one in a try that catches '
        'everything', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int firstAbove(List<int> values, int limit) =>
    values.firstWhere((value) => value > limit, orElse: () => limit);

int lastAbove(List<int> values, int limit) {
  try {
    return values.lastWhere((value) => value > limit);
  } catch (error) {
    return limit;
  }
}
''', []),
      );
    });
  });
}
