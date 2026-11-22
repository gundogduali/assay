import '../foundation/basic_types.dart';
import '../scheduler/ticker.dart';
import 'animation.dart';

class AnimationController extends Animation<double> {
  external AnimationController({
    double? value,
    Duration? duration,
    Duration? reverseDuration,
    String? debugLabel,
    double lowerBound = 0.0,
    double upperBound = 1.0,
    required TickerProvider vsync,
  });

  external Duration? duration;

  @override
  external double get value;

  external set value(double newValue);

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

  external TickerFuture forward({double? from});

  external TickerFuture reverse({double? from});

  external TickerFuture repeat({
    double? min,
    double? max,
    bool reverse = false,
    Duration? period,
  });

  external void stop({bool canceled = true});

  external void reset();

  external void dispose();
}
