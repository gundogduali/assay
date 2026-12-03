import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/analyzer_host.dart';
import '../support/text_places.dart';

/// The analyzer-host tests of `truncating_comparator`: a part of the places
/// of its own-harness tests in the `assay_cli` package, which resolve
/// against the whole SDK.
void main() {
  const rule = TruncatingComparator();

  const source = '''
class Item {
  Item(this.price, this.count);

  final double price;

  final int count;
}

void sortBy(List<Item> items, int Function(Item, Item) compare) {}

void order(List<Item> items) {
  sortBy(items, (a, b) => (a.price - b.price).toInt());
}
''';

  group('truncating_comparator in the analyzer host', () {
    test(
      'a comparator given to a function that returns a difference of doubles '
      'cut by toInt, with the message and the how-to-fix text of the '
      'rule',
      () async {
        await inAnalyzerHost(rule, (host) async {
          await host.assertViolations(source, [
            rangeOfText(source, '(a.price - b.price).toInt()'),
          ]);

          final diagnostic = host
              .violationsAmong(host.result.diagnostics)
              .single;
          expect(diagnostic.message, rule.message);
          expect(diagnostic.correctionMessage, rule.howToFix);
        });
      },
    );

    test('nothing for a difference of two ints or a comparison', () async {
      await inAnalyzerHost(
        rule,
        (host) => host.assertViolations('''
class Item {
  Item(this.price, this.count);

  final double price;

  final int count;
}

void sortBy(List<Item> items, int Function(Item, Item) compare) {}

void order(List<Item> items) {
  sortBy(items, (a, b) => (a.count - b.count).toInt());
  sortBy(items, (a, b) => a.price.compareTo(b.price));
}
''', []),
      );
    });

    test('the fix compares the two numbers', () async {
      String? fixed;
      await inAnalyzerHost(rule, (host) async {
        fixed = await host.fixedAt(source);
      });
      expect(
        fixed,
        source.replaceFirst(
          '(a.price - b.price).toInt()',
          'a.price.compareTo(b.price)',
        ),
      );
    });
  });
}
