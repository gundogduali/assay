import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `mixin_applied_again`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = MixinAppliedAgain();

  const source = '''
mixin Logging {}

class Base with Logging {}

class Panel extends Base with Logging {}
''';

  group('mixin_applied_again in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'Logging', inside: 'extends Base with Logging'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
mixin Logging {
  String who() => 'logging';
}

class Base with Logging {}

class Quiet extends Base {
  @override
  String who() => 'quiet';
}

class Again extends Quiet with Logging {}
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
mixin Logging {}

class Base with Logging {}

class Panel extends Base {}
''');
    });
  });
}
