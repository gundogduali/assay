import '../foundation/key.dart';
import 'framework.dart';

class Container extends StatelessWidget {
  external Container({Key? key, double? width, double? height, Widget? child});

  external Widget? get child;

  @override
  external Widget build(BuildContext context);
}
