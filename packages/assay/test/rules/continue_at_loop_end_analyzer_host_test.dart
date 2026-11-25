import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `continue_at_loop_end`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ContinueAtLoopEnd();

  const source = '''
void show(List<int> values) {
  for (final value in values) {
    print(value);
    continue;
  }
}
''';

  group('continue_at_loop_end in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) =>
            host.assertViolations(source, [rangeOfText(source, 'continue;')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void show(List<int> values) {
  for (final value in values) {
    if (value.isEven) {
      print(value);
      continue;
    }
    print('odd');
  }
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
void show(List<int> values) {
  for (final value in values) {
    print(value);
  }
}
''');
    });
  });
}
