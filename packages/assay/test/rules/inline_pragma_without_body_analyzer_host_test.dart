import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `inline_pragma_without_body`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = InlinePragmaWithoutBody();

  const source = '''
abstract class Shape {
  @pragma('vm:prefer-inline')
  double area();
}
''';

  group('inline_pragma_without_body in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, "@pragma('vm:prefer-inline')"),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class Box {
  @pragma('vm:prefer-inline')
  int grow() => 1;
}

abstract class Shape {
  @pragma('vm:entry-point')
  double area();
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
abstract class Shape {
  double area();
}
''');
    });
  });
}
