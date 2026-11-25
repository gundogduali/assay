import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `return_at_function_end`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = ReturnAtFunctionEnd();

  const source = '''
void greet(String name) {
  print(name);
  return;
}
''';

  group('return_at_function_end in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) =>
            host.assertViolations(source, [rangeOfText(source, 'return;')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void greet(String name, bool ready) {
  if (!ready) {
    print('wait');
    return;
  }
  print(name);
}

void nothing() {
  return;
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
void greet(String name) {
  print(name);
}
''');
    });
  });
}
