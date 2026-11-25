import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `cast_to_own_type`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = CastToOwnType();

  /// A collection of `dart:core` with a `cast`, which the mock SDK of the
  /// host does not give its lists.
  const pile = ResolvedAgainst(
    coreDeclarations: '''
abstract class Pile<E> {
  Pile<R> cast<R>();
}
''',
  );

  const source = '''
Pile<String> texts(Pile<String> names) => names.cast<String>();
''';

  group('cast_to_own_type in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        against: pile,
        (host) => host.assertViolations(source, [rangeOfText(source, 'cast')]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        against: pile,
        (host) => host.assertViolations('''
Pile<num> wide(Pile<int> counts) => counts.cast<num>();
Pile<String> texts(dynamic json) => json.cast<String>();
''', []),
      );
    });

    test('the fix applies at the violation', () async {
      String? fixed;
      await inAnalyzerHost(rule, against: pile, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(fixed, '''
Pile<String> texts(Pile<String> names) => names;
''');
    });
  });
}
