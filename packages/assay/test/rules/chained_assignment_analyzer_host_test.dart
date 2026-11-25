import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `chained_assignment`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ChainedAssignment();

  const source = '''
void reset() {
  var first = 1;
  var second = 2;
  first = second = 0;
  print(first + second);
}
''';

  group('chained_assignment in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'first = second = 0'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void reset() {
  var first = 1;
  var second = 2;
  first = 0;
  second = first;
  print(first + second);
}
''', []),
      );
    });
  });
}
