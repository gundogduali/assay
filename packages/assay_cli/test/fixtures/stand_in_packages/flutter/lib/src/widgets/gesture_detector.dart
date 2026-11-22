import '../foundation/basic_types.dart';
import 'framework.dart';

class GestureDetector extends StatelessWidget {
  const GestureDetector({super.key, this.onTap, this.child});

  final VoidCallback? onTap;

  final Widget? child;

  @override
  external Widget build(BuildContext context);
}
