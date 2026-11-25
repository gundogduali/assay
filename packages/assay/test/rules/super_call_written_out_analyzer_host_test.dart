import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `super_call_written_out`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = SuperCallWrittenOut();

  const source = '''
class Plain {
  Plain() : super();
}
''';

  group('super_call_written_out in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) =>
            host.assertViolations(source, [rangeOfText(source, 'super()')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class Base {
  Base([this.size = 0]);
  final int size;
}

class Child extends Base {
  Child() : super(0);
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
class Plain {
  Plain();
}
''');
    });
  });
}
