import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `public_representation_field`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = PublicRepresentationField();

  const source = '''
extension type UserId(String value) {}
''';

  group('public_representation_field in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [rangeOfText(source, 'value')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
extension type UserId(String _value) {}

extension type _Secret(String value) {}

extension type Name(String text) implements String {}
''', []),
      );
    });
  });
}
