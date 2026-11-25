import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `type_filter_keeps_everything`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = TypeFilterKeepsEverything();

  const source = '''
Iterable<String> texts(List<String> names) => names.whereType<String>();
''';

  group('type_filter_keeps_everything in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) =>
            host.assertViolations(source, [rangeOfText(source, 'whereType')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
Iterable<int> counts(List<num> values) => values.whereType<int>();
Iterable<Object> objects(List<dynamic> values) => values.whereType<Object>();
''', []),
      );
    });
  });
}
