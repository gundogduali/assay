import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `misspelled_pragma`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = MisspelledPragma();

  const source = '''
@pragma('vm:entry_point')
void callback() {}
''';

  group('misspelled_pragma in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, "'vm:entry_point'"),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
@pragma('vm:entry-point')
@pragma('vm:new-and-unheard-of')
void callback() {}
''', []),
      );
    });
  });
}
