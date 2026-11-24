import '../foundation/basic_types.dart';
import 'framework.dart';

enum HitTestBehavior { deferToChild, opaque, translucent }

class GestureDetector extends StatelessWidget {
  const GestureDetector({
    super.key,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.behavior,
    this.child,
  });

  final VoidCallback? onTap;

  final VoidCallback? onDoubleTap;

  final VoidCallback? onLongPress;

  final HitTestBehavior? behavior;

  final Widget? child;

  @override
  external Widget build(BuildContext context);
}
