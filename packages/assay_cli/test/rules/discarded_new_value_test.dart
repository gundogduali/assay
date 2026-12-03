import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = DiscardedNewValue();

  /// Asserts that the rule reports [source] exactly at [texts], each the
  /// first appearance of its text.
  Future<void> expectReported(String source, List<String> texts) async {
    expect(await violationsOf(rule, source), [
      for (final text in texts)
        isViolationOf(rule.name, rangeOfText(source, text)),
    ]);
  }

  group('discarded_new_value declares', () {
    test('that it is a blocking Dart rule whose lowest preset is '
        'recommended, without a fix and without rule parameters of its '
        'own', () {
      expect(rule.name, 'discarded_new_value');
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

  group('discarded_new_value reports', () {
    test('a trim whose result is dropped, at the call, with a message that '
        'names the member and the how-to-fix text of the rule', () async {
      const source = '''
String clean(String name) {
  name.trim();
  return name;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'name.trim()')),
      ]);
      expect(
        violations.single.message,
        "The result of 'trim' is dropped, so this call changes nothing: it "
        'returns a new value and leaves the one it is called on as it was.',
      );
      expect(violations.single.howToFix, rule.howToFix);
    });

    test('the members of String, of the numbers and of DateTime that give a '
        'new value, also null-aware and in parentheses', () async {
      await expectReported(
        '''
void run(String text, String? maybe, int count, double price, num total,
    DateTime start) {
  text.toUpperCase();
  text.replaceAll('a', 'b');
  text.substring(1);
  text.padLeft(4);
  maybe?.trimRight();
  (text.toLowerCase());
  count.clamp(0, 9);
  price.round();
  total.abs();
  count.toDouble();
  start.add(const Duration(days: 1));
  start.toUtc();
}
''',
        [
          'text.toUpperCase()',
          "text.replaceAll('a', 'b')",
          'text.substring(1)',
          'text.padLeft(4)',
          'maybe?.trimRight()',
          'text.toLowerCase()',
          'count.clamp(0, 9)',
          'price.round()',
          'total.abs()',
          'count.toDouble()',
          'start.add(const Duration(days: 1))',
          'start.toUtc()',
        ],
      );
    });

    test('a lazy member of an iterable, a list or a set, whose callback '
        'never runs, with a message that says so', () async {
      const source = '''
void save(int id) {}

void run(List<int> ids, Set<String> names, Iterable<Object> values) {
  ids.map(save);
  ids.where((id) => id > 0).map(save);
  names.skip(1);
  values.whereType<int>();
  ids.cast<num>();
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, rangeOfText(source, 'ids.map(save)')),
        isViolationOf(
          rule.name,
          rangeOfText(source, 'ids.where((id) => id > 0).map(save)'),
        ),
        isViolationOf(rule.name, rangeOfText(source, 'names.skip(1)')),
        isViolationOf(
          rule.name,
          rangeOfText(source, 'values.whereType<int>()'),
        ),
        isViolationOf(rule.name, rangeOfText(source, 'ids.cast<num>()')),
      ]);
      expect(
        violations.first.message,
        "The result of 'map' is dropped, so this call does nothing: it "
        'gives a lazy iterable, which runs nothing until it is read.',
      );
    });

    test('a copyWith of any type that returns a value, also one called '
        'through a getter as a generated one is', () async {
      await expectReported(
        '''
class Item {
  const Item(this.label);

  final String label;

  Item copyWith({String? label}) => Item(label ?? this.label);
}

class ItemCopier {
  const ItemCopier(this._item);

  final Item _item;

  Item call({String? label}) => _item.copyWith(label: label);
}

class Order {
  const Order(this.item);

  final Item item;

  ItemCopier get copyWith => ItemCopier(item);
}

void rename(Item item, Order order) {
  item.copyWith(label: 'new');
  order.copyWith(label: 'new');
}
''',
        ["item.copyWith(label: 'new')", "order.copyWith(label: 'new')"],
      );
    });

    test('the updater of a for loop', () async {
      await expectReported(
        '''
int days(DateTime start, DateTime end) {
  var count = 0;
  for (var day = start; day.isBefore(end); day.add(const Duration(days: 1))) {
    count++;
  }
  return count;
}
''',
        ['day.add(const Duration(days: 1))'],
      );
    });

    test('a lazy member of an iterable that another library of the SDK '
        'declares, of a ListBase and of a ListQueue', () async {
      await expectReported(
        '''
import 'dart:collection';

class Row extends ListBase<int> {
  final List<int> _cells = [];

  @override
  int get length => _cells.length;

  @override
  set length(int value) => _cells.length = value;

  @override
  int operator [](int index) => _cells[index];

  @override
  void operator []=(int index, int value) => _cells[index] = value;
}

void run(Row row, ListQueue<int> waiting) {
  row.map((cell) => cell + 1);
  waiting.where((id) => id > 0);
}
''',
        ['row.map((cell) => cell + 1)', 'waiting.where((id) => id > 0)'],
      );
    });

    test('a call over more than one line at the name of its member, and a '
        'call on one line at the whole call', () async {
      const source = '''
class Settings {
  const Settings(this.label);

  final String label;

  Settings copyWith({String? label}) => Settings(label ?? this.label);
}

void run(Settings settings, String name) {
  settings.copyWith(
    label: 'a',
  );
  name.trim();
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'copyWith', occurrence: 1),
        ),
        isViolationOf(rule.name, rangeOfText(source, 'name.trim()')),
      ]);
    });
  });

  group('discarded_new_value does not report', () {
    test('a result that is assigned, returned, passed, awaited, read on '
        'or the section of a cascade', () async {
      await expectReported('''
Future<String> load(String text) async => text;

Future<List<String>> run(String text, List<int> ids) async {
  var name = text.trim();
  name = name.toUpperCase();
  print(text.substring(1));
  ids.map((id) => id + 1).forEach(print);
  text..trim();
  final loaded = await load(text.trim());
  return [name.trimLeft(), loaded];
}
''', []);
    });

    test('toList and toSet, which run the iterable, a method that changes '
        'its receiver, and Map.map, which runs its callback at once', () async {
      await expectReported('''
void run(List<int> ids, Map<String, int> counts, Set<int> seen) {
  ids.map(print).toList();
  ids.where((id) => id > 0).toSet();
  ids.add(1);
  ids.replaceRange(0, 1, [2]);
  seen.add(2);
  counts.map((key, value) => MapEntry(key, value + 1));
}
''', []);
    });

    test('a member of the same name of another type, a copyWith that '
        'returns nothing or a future, and a call on dynamic', () async {
      await expectReported('''
class Text {
  Text trim() => this;
}

class Editor {
  void copyWith({String? label}) {}
}

class Store {
  Future<Store> copyWith() async => this;
}

void run(Text text, Editor editor, Store store, dynamic value) {
  text.trim();
  editor.copyWith(label: 'a');
  store.copyWith();
  value.trim();
}
''', []);
    });
    test('a call in the body of a try that has a catch clause, which may be '
        'made to see whether it throws', () async {
      await expectReported('''
bool fits(String text, int end) {
  try {
    text.substring(0, end);
    return true;
  } on RangeError {
    return false;
  }
}

bool parses(String text) {
  try {
    text.trim();
  } catch (_) {
    return false;
  }
  return true;
}
''', []);
    });

    test('anything on the test side of a project', () async {
      expect(
        await violationsOf(rule, '''
void run(String name, DateTime start) {
  name.trim();
  start.add(const Duration(days: 1));
}
''', placed: const Placed(path: 'test/names_test.dart')),
        isEmpty,
      );
    });
  });

  group("discarded_new_value, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
void run(String text) {
  // A benchmark measures the cost of the call alone.
  // ignore: discarded_new_value
  text.trim();
  text.trim();
}
''';
      expect(await violationsOf(rule, source), [
        isViolationOf(
          rule.name,
          rangeOfText(source, 'text.trim()', occurrence: 1),
        ),
      ]);
    });
  });
}
