import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `record_inside_record`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = RecordInsideRecord();

  const source = '''
(int, (String, bool)) parse() => (1, ('a', true));
''';

  group('record_inside_record in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, '(int, (String, bool))'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
typedef Pair = (int, int);

(String, Pair) named() => ('a', (1, 2));
(int, List<(int, int)>) group() => (1, [(1, 2)]);
''', []),
      );
    });
  });
}
