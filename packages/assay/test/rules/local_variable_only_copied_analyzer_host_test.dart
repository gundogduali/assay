import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `local_variable_only_copied`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = LocalVariableOnlyCopied();

  const source = '''
void run(int seed) {
  final sum = seed + 1;
  final result = sum;
  print(result);
}
''';

  group('local_variable_only_copied in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'sum = seed + 1'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int run(List<int> values) {
  final before = values.length;
  values.add(1);
  final count = before;
  final shown = count * 2;
  return shown;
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
void run(int seed) {
  final result = seed + 1;
  print(result);
}
''');
    });
  });
}
