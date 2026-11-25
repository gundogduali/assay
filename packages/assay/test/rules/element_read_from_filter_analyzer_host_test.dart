import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `element_read_from_filter`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = ElementReadFromFilter();

  const source = '''
int big(List<int> values) => values.where((value) => value > 2).first;
''';

  group('element_read_from_filter in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [rangeOfText(source, 'first')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int big(List<int> values) {
  final big = values.where((value) => value > 2);
  return big.isEmpty ? values.first : big.first;
}
''', []),
      );
    });
  });
}
