import '../foundation/change_notifier.dart';

enum AnimationStatus { dismissed, forward, reverse, completed }

typedef AnimationStatusListener = void Function(AnimationStatus status);

abstract class Animation<T> extends Listenable implements ValueListenable<T> {
  const Animation();

  void addStatusListener(AnimationStatusListener listener);

  void removeStatusListener(AnimationStatusListener listener);

  AnimationStatus get status;
}
