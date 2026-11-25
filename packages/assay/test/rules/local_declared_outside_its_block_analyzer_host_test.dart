import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `local_declared_outside_its_block`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = LocalDeclaredOutsideItsBlock();

  const source = '''
void show(bool total, int sum) {
  const label = 'Total';
  if (total) {
    print(label);
  }
}
''';

  group('local_declared_outside_its_block in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'label', inside: 'const label'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void show(bool total, List<int> items) {
  final count = items.length;
  if (total) {
    print(count);
  }
  const step = 2;
  for (final item in items) {
    print(item + step);
  }
}
''', []),
      );
    });
  });
}
