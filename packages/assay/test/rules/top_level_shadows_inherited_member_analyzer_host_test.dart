import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `top_level_shadows_inherited_member`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = TopLevelShadowsInheritedMember();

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

  group('top_level_shadows_inherited_member in the analyzer host', () {
    test('a top-level name over an inherited getter', () async {
      await expectViolations(
        '''
int size = 1;

class Sized {
  int get size => 2;
}

class Reader extends Sized {
  int read() => size + 0;
}
''',
        ['size + 0'],
      );
    });

    test(
      'nothing where the class declares the member or writes this',
      () async {
        await expectViolations('''
int size = 1;

class Sized {
  int get size => 2;
}

class Reader extends Sized {
  int read() => this.size;
}
''', []);
      },
    );
  });
}
