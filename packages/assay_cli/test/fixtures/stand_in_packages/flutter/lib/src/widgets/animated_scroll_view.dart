import '../animation/animation.dart';
import '../rendering/sliver_grid.dart';
import 'framework.dart';
import 'scroll_controller.dart';

typedef AnimatedItemBuilder =
    Widget Function(
      BuildContext context,
      int index,
      Animation<double> animation,
    );

class AnimatedList extends StatefulWidget {
  const AnimatedList({
    super.key,
    required this.itemBuilder,
    this.initialItemCount = 0,
    this.controller,
    this.shrinkWrap = false,
  });

  final AnimatedItemBuilder itemBuilder;

  final int initialItemCount;

  final ScrollController? controller;

  final bool shrinkWrap;

  @override
  external State<AnimatedList> createState();
}

class AnimatedGrid extends StatefulWidget {
  const AnimatedGrid({
    super.key,
    required this.itemBuilder,
    required this.gridDelegate,
    this.initialItemCount = 0,
    this.controller,
  });

  final AnimatedItemBuilder itemBuilder;

  final SliverGridDelegate gridDelegate;

  final int initialItemCount;

  final ScrollController? controller;

  @override
  external State<AnimatedGrid> createState();
}
