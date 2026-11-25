import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `catch_only_rethrows`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = CatchOnlyRethrows();

  const source = '''
void load() {
  try {
    print('load');
  } on FormatException {
    print('bad');
  } catch (error) {
    rethrow;
  }
}
''';

  group('catch_only_rethrows in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'catch (error) {\n    rethrow;\n  }'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
void load() {
  try {
    print('load');
  } on FormatException {
    rethrow;
  } catch (error) {
    print(error);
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
void load() {
  try {
    print('load');
  } on FormatException {
    print('bad');
  }
}
''');
    });
  });
}
