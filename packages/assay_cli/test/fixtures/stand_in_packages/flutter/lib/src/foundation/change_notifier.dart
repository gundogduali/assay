import 'basic_types.dart';

abstract class Listenable {
  const Listenable();

  void addListener(VoidCallback listener);

  void removeListener(VoidCallback listener);
}

abstract class ValueListenable<T> extends Listenable {
  const ValueListenable();

  T get value;
}

mixin class ChangeNotifier implements Listenable {
  external bool get hasListeners;

  @override
  external void addListener(VoidCallback listener);

  @override
  external void removeListener(VoidCallback listener);

  external void dispose();

  external void notifyListeners();
}

class ValueNotifier<T> extends ChangeNotifier implements ValueListenable<T> {
  external ValueNotifier(T value);

  @override
  external T get value;

  external set value(T newValue);
}
