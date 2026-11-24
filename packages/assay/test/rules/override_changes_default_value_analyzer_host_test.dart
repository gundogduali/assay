import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `override_changes_default_value`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = OverrideChangesDefaultValue();

  /// Asserts that the rule reports [source] exactly at the first appearance
  /// of each of [texts].
  Future<void> expectViolations(String source, List<String> texts) =>
      inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          for (final text in texts) rangeOfText(source, text),
        ]),
      );

  group('override_changes_default_value in the analyzer host', () {
    test('an override with another default', () async {
      await expectViolations(
        '''
class Base {
  int draw({int width = 80}) => width;
}

class Narrow extends Base {
  @override
  int draw({int width = 40}) => width;
}
''',
        ['int width = 40'],
      );
    });

    test('nothing for the same default and a base without one', () async {
      await expectViolations('''
class Base {
  int draw({int width = 80, int? height}) => width;
}

class Same extends Base {
  @override
  int draw({int width = 80, int? height = 3}) => width + (height ?? 0);
}
''', []);
    });
  });
}
