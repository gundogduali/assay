// Declarations that nothing uses and that the analyzer does not report
// where unused_code does: one it does not judge, one it counts a use of,
// one it reports at another place. unused_code reports each itself.
void unusedPublicFunction() {}

extension _UnusedExtension on int {}

extension _ExtensionWithMember on int {
  int get twice => this * 2;
}

mixin _Mixed {}

class _Alias = Object with _Mixed;

class Lone {
  Lone._only(int value);
}

class _Worker {
  void work() {}

  int value = 0;
}

int _viaLocal() {
  int again() => _viaLocal();
  return again();
}

class Recurring {
  void _viaLocalMember() {
    void again() => _viaLocalMember();
    again();
  }
}

enum _SelfParsing {
  only;

  static _SelfParsing parse(String name) => _SelfParsing.values.byName(name);
}

mixin _SelfReturning {
  _SelfReturning get self => this;
}

extension type _SelfMaking(int value) {
  _SelfMaking twice() => _SelfMaking(value * 2);
}

final List<void Function()> _selfClearing = [() => _selfClearing.clear()];

class SelfReading {
  late final int _selfRead = _selfRead + 1;
}

class _Accessors {
  int get _readFromSetter => 1;

  set _readFromSetter(int value) => print(_readFromSetter);
}

class _Aliased {
  _Aliased();

  _Aliased.throughAlias();
}

typedef PublicAliased = _Aliased;

class Forwarded {
  Forwarded();

  Forwarded._throughMixin();
}

mixin Mixing {}

class Applied = Forwarded with Mixing;

void useKept() {
  Lone? lone;
  print([lone, _Worker(), Recurring(), SelfReading(), _Accessors()]);
  print([PublicAliased(), Applied._throughMixin()]);
}
