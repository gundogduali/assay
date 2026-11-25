import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `receiver_passed_to_itself`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = ReceiverPassedToItself();

  const source = '''
void twice(List<int> items) {
  items.addAll(items);
}
''';

  group('receiver_passed_to_itself in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'items.addAll(items)'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void shift(List<int> items, List<int> other) {
  items.addAll(other);
}
''', []),
      );
    });
  });
}
