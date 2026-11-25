import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `uneven_digit_groups`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = UnevenDigitGroups();

  const source = '''
const price = 1_000_00;
''';

  group('uneven_digit_groups in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) =>
            host.assertViolations(source, [rangeOfText(source, '1_000_00')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
const a = 1_000_000;
const b = 0xFFFF_FFFF;
const c = 1_000.000_1;
''', []),
      );
    });
  });
}
