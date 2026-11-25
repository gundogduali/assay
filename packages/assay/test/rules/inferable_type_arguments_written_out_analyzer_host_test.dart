import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `inferable_type_arguments_written_out`: a part of the places of its
/// own-harness tests in the `assay_cli` package, which resolve against the
/// whole SDK.
void main() {
  const rule = InferableTypeArgumentsWrittenOut();

  const source = '''
final Map<String, int> prices = <String, int>{};
''';

  group('inferable_type_arguments_written_out in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, '<String, int>', inside: '= <String, int>'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
final Iterable<int> wider = <int>[];
final untyped = <int>[];

void build() {
  final List<int> local = <int>[];
  print(local);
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
final Map<String, int> prices = {};
''');
    });
  });
}
