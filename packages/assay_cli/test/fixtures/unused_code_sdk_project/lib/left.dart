// Declarations that nothing uses and that the analyzer reports itself, as
// unused_element or unused_field: unused_code leaves each to it.
part 'left_part.dart';

class _UnusedClass {}

mixin _UnusedMixin {}

enum _UnusedEnum { only }

extension type _UnusedId(int id) {}

typedef _UnusedCallback = void Function();

typedef void _OldStyleCallback();

int _unusedFunction() => 1;

int _countdown(int n) => n == 0 ? 0 : _countdown(n - 1);

int _viaClosure() {
  final again = () => _viaClosure();
  return again();
}

final _unusedVariable = 1;

int get _unusedGetter => 1;

set _unusedSetter(int value) {}

class Holder {
  Holder();

  Holder._unusedNamed();

  int _unusedField = 0;

  static int _unusedStatic = 0;

  void _unusedMethod() {}

  static void _unusedStaticMethod() {}

  int get _unusedMemberGetter => 1;

  void used() {}
}

class _Private {
  _Private();

  _Private.unusedNamed();

  static void unusedStatic() {}

  static int unusedStaticField = 0;
}

extension _PrivateExtension on Holder {
  void unusedMember() {}

  void usedMember() {}
}

extension on Holder {
  void unusedOfUnnamed() {}

  void usedOfUnnamed() {}
}

enum Flag { on, _unusedValue }

enum _State { idle, unusedValue }

enum _Described {
  only;

  /// The [_Described] after this one.
  int get next => index + 1;
}

class Applied {
  Applied();

  Applied._notForwarded();
}

mixin Mixing {}

class Mixed = Applied with Mixing;

void useLeft() {
  Holder()
    ..used()
    ..usedMember()
    ..usedOfUnnamed();
  print([_Private(), Flag.on, _State.idle, Mixed()]);
}
