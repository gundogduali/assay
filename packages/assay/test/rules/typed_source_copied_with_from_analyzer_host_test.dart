import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `typed_source_copied_with_from`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = TypedSourceCopiedWithFrom();

  const source = '''
List<int> copy(List<int> sizes) => List<int>.from(sizes);
''';

  group('typed_source_copied_with_from in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'List<int>.from'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void copies(List<num> numbers, List<dynamic> items) {
  print([List<int>.from(numbers), List<String>.from(items), List.from(numbers)]);
}
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
List<int> copy(List<int> sizes) => List<int>.of(sizes);
''');
    });
  });
}
