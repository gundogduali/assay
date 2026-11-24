import '../foundation/basic_types.dart';
import 'animation.dart';

class AlwaysStoppedAnimation<T> extends Animation<T> {
  const AlwaysStoppedAnimation(this.value);

  @override
  final T value;

  @override
  external AnimationStatus get status;

  @override
  external void addListener(VoidCallback listener);

  @override
  external void removeListener(VoidCallback listener);

  @override
  external void addStatusListener(AnimationStatusListener listener);

  @override
  external void removeStatusListener(AnimationStatusListener listener);
}
