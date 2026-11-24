import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `unreachable_extension_member`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = UnreachableExtensionMember();

  /// Asserts that the rule reports [source] exactly at the first word of
  /// the first appearance of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts)
            rangeOfText(source, text.split(' ').first, inside: text),
        ]),
      );

  group('unreachable_extension_member in the analyzer host', () {
    test('a getter the extended type has', () async {
      await expectViolations(
        '''
class Box {
  int get size => 0;
}

extension Sizes on Box {
  int get size => 1;
}
''',
        ['size => 1'],
      );
    });

    test(
      'nothing for an extension on a nullable type and a static member',
      () async {
        await expectViolations('''
class Box {
  int get size => 0;
}

extension Maybe on Box? {
  int get size => 1;
  static int make() => 0;
}
''', []);
      },
    );
  });
}
