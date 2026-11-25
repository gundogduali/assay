const limit = 3;
final one = 1;
var two = -1;
var three = limit;
var five = const Box(5);
late var six = 1;
final seven = null;
var eight = 'text';
final nine = 1.5;
final ten = true;
var eleven = [1];
var twelve = #symbol;

int counter = 0;

int readsTopLevel() {
  return counter +
      one;
}

class Box {
  const Box(this.value);
  final int value;
  static final four = 'x';
  static var fourteen = 'y';
  static const fifteen = 2;
}

class Holder {
  Holder(this.value) : stored = 1;
  int value;
  int stored;
  int other = 0;

  void stores(Object x, bool flag) {
    value = 1;
    this.other = 2;
    final asMap = x as Map<String, int>;
    final notInt = x is! int;
    while (flag) {
      flag = false;
    }
    final tornOff = stores;
    final result = flag
        ? describe()
        : other;
    final forced = maybe()!;
    final box = Holder(1)
      ..value = 3;
    assert(
      flag,
    );
    print([asMap, notInt, tornOff, result, forced, box]);
  }

  int describe() => 1;
  int? maybe() => 1;

  int reads() {
    return value;
  }

  int readsOnOwnLine() {
    return [
      value,
      other,
    ].length;
  }
}
