import 'package:assay/assay.dart';
import 'package:test/test.dart';

import '../support/rule_harness.dart';
import '../support/text_places.dart';

void main() {
  const rule = ExposedMutableCollection();

  /// The range of the name of the getter [getter] in [source].
  ViolationRange getterIn(String source, String getter) =>
      rangeOfText(source, getter, inside: 'get $getter');

  /// Asserts that the rule reports [source] exactly at the names of
  /// [getters].
  Future<void> expectReported(String source, List<String> getters) async {
    expect(await violationsOf(rule, source), [
      for (final getter in getters)
        isViolationOf(rule.name, getterIn(source, getter)),
    ]);
  }

  group('exposed_mutable_collection declares', () {
    test('that it is an advisory Dart rule whose lowest preset is strict, '
        'without a fix and without rule parameters of its own', () {
      expect(rule.name, 'exposed_mutable_collection');
      expect(rule.tier, Tier.advisory);
      expect(rule.scope, RuleScope.dart);
      expect(rule.lowestPreset, Preset.strict);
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

  group('exposed_mutable_collection reports', () {
    test('a getter typed as a List that gives back a private field, at its '
        'name, with a message and a how-to-fix text that name the getter '
        'and the field', () async {
      const source = '''
class Cart {
  final List<String> _items = [];

  List<String> get items => _items;

  void add(String item) => _items.add(item);
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [isViolationOf(rule.name, getterIn(source, 'items'))]);
      expect(
        violations.single.message,
        "'items' hands out the list '_items' itself, which a caller can "
        "change behind the object's back.",
      );
      expect(
        violations.single.howToFix,
        "Return 'List.unmodifiable(_items)' or 'UnmodifiableListView(_items)', "
        "or type 'items' as an 'Iterable'.",
      );
    });

    test('a Set given back by a block, a nullable Map read through this, '
        'with how-to-fix texts that name their own kinds', () async {
      const source = '''
class Shelf {
  final Set<int> _tags = {};
  Map<String, int>? _prices;

  Set<int> get tags {
    return _tags;
  }

  Map<String, int>? get prices => this._prices;

  void price(String name, int cents) => (_prices ??= {})[name] = cents;
}
''';
      final violations = await violationsOf(rule, source);

      expect(violations, [
        isViolationOf(rule.name, getterIn(source, 'tags')),
        isViolationOf(rule.name, getterIn(source, 'prices')),
      ]);
      expect(
        violations.first.howToFix,
        "Return 'Set.unmodifiable(_tags)' or 'UnmodifiableSetView(_tags)', "
        "or type 'tags' as an 'Iterable'.",
      );
      expect(
        violations.last.message,
        "'prices' hands out the map '_prices' itself, which a caller can "
        "change behind the object's back.",
      );
      expect(
        violations.last.howToFix,
        "Return 'Map.unmodifiable(_prices)' or "
        "'UnmodifiableMapView(_prices)'.",
      );
    });

    test('the getter of a mixin, the static getter of an enum and of a '
        'class, and the getter of an extension type that gives back its '
        'representation', () async {
      const source = '''
mixin Tagged {
  final List<String> _tags = ['new'];

  List<String> get tags => _tags;
}

enum Size {
  small,
  large;

  static final List<Size> _picked = [];

  static List<Size> get picked => _picked;
}

extension type Basket._(List<int> _ids) {
  Basket(List<int> ids) : this._(ids);

  List<int> get ids => _ids;
}

class Registry {
  static final Map<String, int> _counts = {};

  static Map<String, int> get counts => _counts;
}
''';
      await expectReported(source, ['tags', 'picked', 'ids', 'counts']);
    });

    test('a field whose constant value is replaced by an assignment of a '
        'collection that can be changed, and one that an initializer gives '
        'a parameter of the constructor', () async {
      const source = '''
class Queue {
  List<int> _waiting = const [];

  List<int> get waiting => _waiting;

  void open() => _waiting = [];
}

class Menu {
  Menu(List<String> dishes) : _dishes = dishes;

  final List<String> _dishes;

  List<String> get dishes => _dishes;
}
''';
      await expectReported(source, ['waiting', 'dishes']);
    });
  });

  group('exposed_mutable_collection does not report', () {
    test('a getter typed as an Iterable or an unmodifiable view, a private '
        'getter, a public field and a getter that copies', () async {
      await expectReported('''
import 'dart:collection';

class Cart {
  final List<String> _items = [];

  final List<String> shown = [];

  Iterable<String> get items => _items;

  UnmodifiableListView<String> get view => UnmodifiableListView(_items);

  List<String> get _all => _items;

  List<String> get copy => [..._items];

  List<String> get first => _all;
}
''', []);
    });

    test('a field that only ever holds a constant or an unmodifiable '
        'collection, as far as the file shows', () async {
      await expectReported('''
import 'dart:collection';

const _defaults = ['a', 'b'];

class Settings {
  Settings(List<String> names, {bool short = false})
    : _names = List.unmodifiable(names),
      _view = UnmodifiableListView(names),
      _sizes = short ? const [1] : const [1, 2];

  static const _units = {'cm', 'in'};

  final List<String> _names;
  final List<String> _view;
  final List<int> _sizes;
  final Map<String, int> _limits = const {'max': 9};
  List<String> _order = _defaults;
  final UnmodifiableSetView<int> _seen = UnmodifiableSetView({1});

  List<String> get names => _names;
  List<String> get view => _view;
  List<int> get sizes => _sizes;
  Set<String> get units => _units;
  Map<String, int> get limits => _limits;
  List<String> get order => _order;
  Set<int> get seen => _seen;

  void reset() => _order = const [];
}
''', []);
    });

    test('a private field of another declaration, a field read from '
        'another object, and a field of an enum, whose values are all '
        'constants', () async {
      await expectReported('''
enum Size {
  small([1]),
  large([2, 3]);

  const Size(this._steps);

  final List<int> _steps;

  List<int> get steps => _steps;
}

class Base {
  final List<int> _values = [];
}

class Derived extends Base {
  List<int> get values => _values;
}

class Pair {
  Pair(this._other);

  final Pair? _other;
  final List<int> _items = [];

  List<int>? get otherItems => _other?._items;
}
''', []);
    });

    test('a getter of a private class, mixin, enum or extension type, which '
        'only its library can reach', () async {
      await expectReported('''
class _Cart {
  final List<int> _items = [];

  List<int> get items => _items;
}

mixin _Tagged {
  final Set<String> _tags = {};

  Set<String> get tags => _tags;
}

enum _Mode {
  light;

  static final Map<String, int> _counts = {};

  static Map<String, int> get counts => _counts;
}

extension type _Ids(List<int> _raw) {
  List<int> get raw => _raw;
}

void use(_Cart cart, _Tagged tagged, _Ids ids) =>
    print([cart.items, tagged.tags, _Mode.counts, _Mode.light, ids.raw]);
''', []);
    });
  });

  group("exposed_mutable_collection, in assay's engine,", () {
    test('is silenced by a suppression that names it by its name alone, '
        'with its justification', () async {
      const source = '''
class Cart {
  final List<String> _items = [];
  final List<String> _saved = [];

  // The checkout changes the list it is given, by design.
  // ignore: exposed_mutable_collection
  List<String> get items => _items;

  List<String> get saved => _saved;
}
''';
      await expectReported(source, ['saved']);
    });
  });
}
