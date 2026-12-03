import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `exposed_mutable_collection`: a part of the
/// places of its own-harness tests in the `assay_cli` package.
void main() {
  const rule = ExposedMutableCollection();

  group('exposed_mutable_collection in the analyzer host', () {
    test('a getter typed as a List that gives back a private field, with a '
        'message and a how-to-fix text that name the getter and the '
        'field', () async {
      const source = '''
class Cart {
  final List<String> _items = [];

  List<String> get items => _items;

  void add(String item) => _items.add(item);
}
''';
      await inAnalyzerHost(rule, (host) async {
        await host.assertViolations(source, [
          rangeOfText(source, 'items', inside: 'get items'),
        ]);

        final diagnostic = host.violationsAmong(host.result.diagnostics).single;
        expect(
          diagnostic.message,
          "'items' hands out the list '_items' itself, which a caller can "
          "change behind the object's back.",
        );
        expect(
          diagnostic.correctionMessage,
          "Return 'List.unmodifiable(_items)' or "
          "'UnmodifiableListView(_items)', or type 'items' as an "
          "'Iterable'.",
        );
      });
    });

    test('nothing for a getter typed as an Iterable, or for a field that '
        'only holds an unmodifiable list', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class Cart {
  Cart(List<String> items) : _items = List.unmodifiable(items);

  final List<String> _items;
  final List<String> _saved = [];

  List<String> get items => _items;

  Iterable<String> get saved => _saved;
}
''', []),
      );
    });
  });
}
