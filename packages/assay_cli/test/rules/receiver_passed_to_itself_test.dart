import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ReceiverPassedToItself();

  /// Asserts that the rule reports [source] exactly at [places], each a
  /// text with the text around it that tells it apart.
  Future<void> expectReported(
    String source,
    List<(String, String)> places,
  ) async {
    expect(await violationsOf(rule, source), [
      for (final (text, inside) in places)
        isViolationOf(rule.name, rangeOfText(source, text, inside: inside)),
    ]);
  }

  group('receiver_passed_to_itself declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'receiver_passed_to_itself');
      expect(rule.tier, Tier.blocking);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.recommended);
      expect(rule.fix, isNull);
      expect(rule.parameterSchema.own, isEmpty);
    });

    test('a message and a how-to-fix text of one line each, and the address '
        'of its documentation page', () {
      expect(rule.message, isNot(contains('\n')));
      expect(rule.howToFix, isNot(contains('\n')));
      expect(rule.documentationAddress.pathSegments.last, rule.name);
    });
  });

  group('receiver_passed_to_itself reports', () {
    test('a list given to its own addAll, at the call, with the message of '
        'a call that throws', () async {
      const source = '''
void twice(List<int> items) {
  items.addAll(items);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'items.addAll(items)')),
      ]);
      expect(
        violations.single.message,
        "This passes the collection to its own 'addAll', which changes it "
        'while it reads it: that throws a ConcurrentModificationError or '
        'never ends.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test(
      'the calls that throw, change nothing or always answer the same, '
      'on locals, fields, this and a cascade, each with its message',
      () async {
        const source = '''
import 'dart:collection';

class Bag {
  final Set<int> seen = {};
  var counts = <String, int>{};

  void run(Queue<int> queue, String name, Set<int> other) {
    seen.removeAll(seen);
    this.seen.addAll(this.seen);
    counts.addAll(counts);
    queue.addAll(queue);
    other..retainAll(other);
    print(other.containsAll(other));
    print(other.difference(other));
    print(name.contains(name));
    print(name.startsWith(name) && name.endsWith(name));
  }
}
''';
        final violations = await violationsOf(rule, source);

        expect(violations.map((violation) => violation.message), [
          contains("own 'removeAll', which changes it while it reads it"),
          contains("own 'addAll', which then changes nothing"),
          contains("own 'addAll', which then changes nothing"),
          contains("own 'addAll', which changes it while it reads it"),
          contains("own 'retainAll', which then changes nothing"),
          contains("own 'containsAll', whose answer is then always the same"),
          contains("own 'difference', whose answer is then always the same"),
          contains("own 'contains', whose answer is then always the same"),
          contains("own 'startsWith', whose answer is then always the same"),
          contains("own 'endsWith', whose answer is then always the same"),
        ]);
        expect(
          violations.first.range,
          rangeOfText(source, 'seen.removeAll(seen)'),
        );
      },
    );
  });

  group('receiver_passed_to_itself is silent for', () {
    test('methods that mean the same value, such as setRange, followedBy and '
        'compareTo, and contains of a collection', () async {
      await expectReported('''
void shift(List<int> items, String name) {
  items.setRange(1, 2, items);
  print(items.followedBy(items));
  print(name.compareTo(name));
  print(items.contains(items));
  items.insertAll(0, items);
}
''', []);
    });

    test('another collection, a getter or a call that may give another '
        'object, and an override in the project', () async {
      await expectReported('''
import 'dart:collection';

class Store {
  List<int> get items => [1, 2];

  List<int> make() => [3];
}

class Own extends ListBase<int> {
  final List<int> _inner = [];

  @override
  int get length => _inner.length;

  @override
  set length(int value) => _inner.length = value;

  @override
  int operator [](int index) => _inner[index];

  @override
  void operator []=(int index, int value) => _inner[index] = value;

  @override
  void addAll(Iterable<int> iterable) => _inner.addAll(iterable.toList());
}

void run(List<int> a, List<int> b, Store store, Own own) {
  a.addAll(b);
  store.items.addAll(store.items);
  store.make().addAll(store.make());
  own.addAll(own);
}
''', []);
    });
  });
}
