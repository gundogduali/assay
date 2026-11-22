import 'framework.dart';
import 'scroll_controller.dart';

class SingleChildScrollView extends StatelessWidget {
  const SingleChildScrollView({super.key, this.controller, this.child});

  final ScrollController? controller;

  final Widget? child;

  @override
  external Widget build(BuildContext context);
}
