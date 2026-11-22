abstract class Key {
  const factory Key(String value) = ValueKey<String>;

  const Key.empty();
}

abstract class LocalKey extends Key {
  const LocalKey() : super.empty();
}

class ValueKey<T> extends LocalKey {
  const ValueKey(this.value);

  final T value;
}

class UniqueKey extends LocalKey {
  external UniqueKey();
}
