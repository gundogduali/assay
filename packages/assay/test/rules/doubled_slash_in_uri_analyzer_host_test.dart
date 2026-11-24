import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `doubled_slash_in_uri`: a part of the places
/// of its own-harness tests in the `assay_cli` package, which resolve
/// against the whole SDK.
void main() {
  const rule = DoubledSlashInUri();

  const source = '''
import 'src//state.dart';

int read() => counter;
''';

  group('doubled_slash_in_uri in the analyzer host', () {
    /// Asserts that the rule reports [text], beside the file its URI
    /// names, exactly at [places].
    Future<void> expectViolations(String text, List<ViolationRange> places) =>
        inAnalyzerHost(rule, (host) async {
          host.newFile(
            '${host.testPackageLibPath}/src/state.dart',
            'int counter = 0;\n',
          );
          await host.assertViolations(text, places);
        });

    test('an import with a doubled slash', () async {
      await expectViolations(source, [
        rangeOfText(source, "'src//state.dart'"),
      ]);
    });

    test('nothing for an import with single slashes', () async {
      await expectViolations(source.replaceAll('//', '/'), []);
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        host.newFile(
          '${host.testPackageLibPath}/src/state.dart',
          'int counter = 0;\n',
        );
        fixed = await host.fixedAt(source);
      });
      expect(fixed, source.replaceAll('//', '/'));
    });
  });
}
