import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `discarded_new_value`: a part of the places
/// of its own-harness tests in the `assay_cli` package, which resolve
/// against the whole SDK.
void main() {
  const rule = DiscardedNewValue();

  group('discarded_new_value in the analyzer host', () {
    test('a dropped toUpperCase and a dropped map, with a message that names '
        'the member and the how-to-fix text of the rule', () async {
      const source = '''
void run(String text, List<int> ids) {
  text.toUpperCase();
  ids.map((id) => id + 1);
}
''';
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, 'text.toUpperCase()'),
          rangeOfText(source, 'ids.map((id) => id + 1)'),
        ]);

        final diagnostics = host.violationsAmong(host.result.diagnostics);
        expect(
          diagnostics.first.message,
          "The result of 'toUpperCase' is dropped, so this call changes "
          'nothing: it returns a new value and leaves the one it is called '
          'on as it was.',
        );
        expect(diagnostics.first.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a result that is used, or a method that changes its '
        'receiver', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
String run(String text, List<int> ids) {
  ids.add(1);
  ids.map((id) => id + 1).toList();
  return text.toUpperCase();
}
''', []),
      );
    });
  });
}
