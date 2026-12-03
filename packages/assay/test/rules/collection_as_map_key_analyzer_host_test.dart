import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `collection_as_map_key`: a part of the places
/// of its own-harness tests in the `assay_cli` package, which resolve
/// against the whole SDK.
void main() {
  const rule = CollectionAsMapKey();

  group('collection_as_map_key in the analyzer host', () {
    test('a map typed with a list for its keys and the first key of a '
        'literal keyed by lists, with the message and the how-to-fix text '
        'of the rule', () async {
      const source = '''
final Map<List<int>, String> labels = {};

final names = {[1, 2]: 'a'};
''';
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, 'List<int>'),
          rangeOfText(source, '[1, 2]'),
        ]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).first;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for a map keyed by identity on purpose, or by '
        'records', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
final Map<List<int>, String> byIdentity = Map.identity();

final Map<(int, int), String> byRecord = {(1, 2): 'a'};
''', []),
      );
    });
  });
}
