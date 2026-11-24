import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';

/// The analyzer-host tests of `duplicate_map_key`: a part of the
/// places of its own-harness tests in the `assay_cli` package, which
/// resolve against the whole SDK.
void main() {
  const rule = DuplicateMapKey();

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

  group('duplicate_map_key in the analyzer host', () {
    test('a key that repeats a parameter, at the key that repeats, with the '
        'message and the how-to-fix text of the rule', () async {
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(
          '''
Map<String, int> scores(String home, String away) => {
  home: 1,
  away: 2,
  home: 3,
};
''',
          [at(4, 3, 'home')],
        );

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(diagnostic.message, rule.message);
        expect(diagnostic.correctionMessage, rule.howToFix);
      });
    });

    test('nothing for constant keys, a getter of the source or an entry under '
        'an if', () async {
      await expectViolations('''
class Ids {
  int _next = 0;
  int get next => _next++;
}

Map<Object, int> build(Ids ids, String key, bool more) => {
  ids.next: 1,
  ids.next: 2,
  key: 3,
  if (more) key: 4,
};
''', []);
    });

    test(
      'nothing under a suppression that names the rule by its name alone',
      () async {
        await expectViolations('''
Map<String, int> scores(String home) => {
  home: 1,
  // The second entry replaces the first on purpose, as the format asks.
  // ignore: duplicate_map_key
  home: 2,
};
''', []);
      },
    );
  });
}
