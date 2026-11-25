import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `future_awaited_too_late`: a part of the places of its
/// own-harness tests in the `assay_cli` package.
void main() {
  const rule = FutureAwaitedTooLate();

  const source = '''
Future<int> loadA() async => 1;
Future<int> loadB() async => 2;

Future<int> both() async {
  final a = loadA();
  final b = await loadB();
  return b + await a;
}
''';

  group('future_awaited_too_late in the analyzer host', () {
    test('reports its violation', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations(source, [
          rangeOfText(source, 'a', inside: 'a = loadA'),
        ]),
      );
    });

    test('is silent where its precision asks it to be', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
Future<int> loadA() async => 1;
Future<int> loadB() async => 2;

Future<int> both() async {
  final a = loadA();
  final x = await a;
  final y = await loadB();
  return x + y;
}
''', []),
      );
    });
  });
}
