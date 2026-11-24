import '../painting/edge_insets.dart';
import '../rendering/box.dart';
import 'framework.dart';

enum Orientation { portrait, landscape }

class MediaQueryData {
  const MediaQueryData({
    this.size = const Size(0, 0),
    this.padding = const EdgeInsets.all(0),
    this.devicePixelRatio = 1,
  });

  final Size size;

  final EdgeInsets padding;

  final double devicePixelRatio;

  external Orientation get orientation;
}

class MediaQuery extends InheritedWidget {
  const MediaQuery({super.key, required this.data, required super.child});

  final MediaQueryData data;

  external static MediaQueryData of(BuildContext context);

  external static MediaQueryData? maybeOf(BuildContext context);

  external static Size sizeOf(BuildContext context);

  external static Size? maybeSizeOf(BuildContext context);

  external static EdgeInsets paddingOf(BuildContext context);

  external static EdgeInsets? maybePaddingOf(BuildContext context);

  external static double devicePixelRatioOf(BuildContext context);

  @override
  external bool updateShouldNotify(MediaQuery oldWidget);
}
