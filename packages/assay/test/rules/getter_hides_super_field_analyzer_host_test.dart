import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `getter_hides_super_field`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = GetterHidesSuperField();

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

  group('getter_hides_super_field in the analyzer host', () {
    test('a getter over a field passed to super', () async {
      await expectViolations(
        '''
class Base {
  Base(this.value);

  final int value;
}

class Child extends Base {
  Child(super.value);

  @override
  int get value => 0;
}
''',
        ['value => 0'],
      );
    });

    test('nothing for a getter that reads super', () async {
      await expectViolations('''
class Base {
  Base(this.value);

  final int value;
}

class Child extends Base {
  Child(super.value);

  @override
  int get value => super.value + 1;
}
''', []);
    });
  });
}
