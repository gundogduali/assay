import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `typedef_for_primitive`: a part of the places
/// of its own-harness tests in the `assay_cli` package.
void main() {
  const rule = TypedefForPrimitive();

  group('typedef_for_primitive in the analyzer host', () {
    test('an alias of an int, with a message and a how-to-fix text that '
        'name the alias and the type', () async {
      const source = '''
typedef OrderId = int;

OrderId next(OrderId id) => id + 1;
''';
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, 'OrderId', inside: 'typedef OrderId'),
        ]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(
          diagnostic.message,
          "'OrderId' is another name for 'int' and no type of its own, so "
          "any 'int' is taken where 'OrderId' is asked.",
        );
        expect(
          diagnostic.correctionMessage,
          "Make 'OrderId' an extension type, such as 'extension type const "
          "OrderId(int value) {}'.",
        );
      });
    });

    test('nothing for an alias of a collection or of a function type, or '
        'for an extension type', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
typedef Ids = List<int>;
typedef Parse = int Function(String text);

extension type const OrderId(int value) {}
''', []),
      );
    });
  });
}
