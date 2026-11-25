import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `mergeable_switch_cases`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = MergeableSwitchCases();

  const source = '''
int code(int value, List<int> log) {
  switch (value) {
    case 1:
      log.add(value);
    case 2:
      log.add(value);
  }
  return 0;
}
''';

  group('mergeable_switch_cases in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) =>
            host.assertViolations(source, [rangeOfText(source, 'case 2:')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
int code(int value, List<int> log) {
  switch (value) {
    case 1:
      break;
    case 2:
      break;
  }
  return switch (value) {
    1 => 0,
    2 => 0,
    _ => 1,
  };
}
''', []),
      );
    });
  });
}
