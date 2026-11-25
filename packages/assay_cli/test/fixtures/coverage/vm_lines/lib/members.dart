const limit = 3;

final negative = -1;
final aliased = limit;
final constant = const Holder(1);
// dart format off
final adjacent = 'a' 'b';
// dart format on
final typedConst = const <int>[1];

external int fromOutside();

class Holder {
  const Holder(this.value);
  final int value;
  static final registry = <String, int>{};
  static int plain = 1;
}

class Widgetish {
  Widgetish(this.title);
  final String title;
  final callback = () {
    print('closure in a field');
  };
  // dart format off
  late final arrow = () =>
      print('arrow');

  int
      get multilineGetter =>
          title.length;
  // dart format on

  void build(List<int> list, bool flag, bool other, int? n) {
    // dart format off
    final chained = title
        .trim()
        .toUpperCase();
    final isInt = (n as Object) is int;
    final cast = n as int;
    if (flag && other) {
      print(1);
    }
    final same = title == chained;
    final negated = -cast;
    final inverted = ~cast;
    n ??= 1;
    final maybe = chained?.trim();
    final made = [
      for (final e in list) e,
      if (flag) 1,
      ...list,
    ];
    describe(
      title,
      count: list.length,
      other: made,
    );
    describe(
      title,
      count: Holder.plain,
      other: list,
    );
    final reg = Holder.registry;
    final text = 'a ${
        title
    } b';
    late final lazy = chained.length;
    const local = 1;
    for (final e in list) {
      if (e > 1) continue;
      if (e < 0) break;
    }
    print([isInt, cast, same, negated, inverted, maybe, reg, text, lazy, local]);
    // dart format on
    return;
  }

  void describe(String a, {required int count, required List<int> other}) {
    print(a);
  }

  Future<void> streams(Stream<int> s) async {
    await for (final e in s) {
      print(e);
    }
  }

  Never fails() => throw StateError('x');

  void throwsValue(Object e) {
    throw e;
  }

  void passesField() {
    // dart format off
    describe(
      title,
      count: 1,
      other: const [],
    );
    // dart format on
  }
}
