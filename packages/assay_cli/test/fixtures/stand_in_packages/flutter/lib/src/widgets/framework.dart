import '../foundation/basic_types.dart';
import '../foundation/key.dart';
import '../rendering/object.dart';

typedef WidgetBuilder = Widget Function(BuildContext context);

abstract class Widget {
  const Widget({this.key});

  final Key? key;
}

abstract class StatelessWidget extends Widget {
  const StatelessWidget({super.key});

  Widget build(BuildContext context);
}

abstract class StatefulWidget extends Widget {
  const StatefulWidget({super.key});

  State<StatefulWidget> createState();
}

abstract class State<T extends StatefulWidget> {
  external T get widget;

  external BuildContext get context;

  external bool get mounted;

  external void initState();

  external void didUpdateWidget(covariant T oldWidget);

  external void didChangeDependencies();

  external void setState(VoidCallback fn);

  external void deactivate();

  external void activate();

  external void reassemble();

  external void dispose();

  Widget build(BuildContext context);
}

abstract class BuildContext {
  Widget get widget;

  bool get mounted;

  T? dependOnInheritedWidgetOfExactType<T extends InheritedWidget>();
}

class GlobalKey<T extends State<StatefulWidget>> extends Key {
  external factory GlobalKey({String? debugLabel});

  external BuildContext? get currentContext;

  external Widget? get currentWidget;

  external T? get currentState;
}

abstract class ProxyWidget extends Widget {
  const ProxyWidget({super.key, required this.child});

  final Widget child;
}

abstract class InheritedWidget extends ProxyWidget {
  const InheritedWidget({super.key, required super.child});

  bool updateShouldNotify(covariant InheritedWidget oldWidget);
}

abstract class ParentDataWidget<T extends ParentData> extends ProxyWidget {
  const ParentDataWidget({super.key, required super.child});
}

abstract class RenderObjectWidget extends Widget {
  const RenderObjectWidget({super.key});

  RenderObject createRenderObject(BuildContext context);

  void updateRenderObject(
    BuildContext context,
    covariant RenderObject renderObject,
  ) {}
}

abstract class LeafRenderObjectWidget extends RenderObjectWidget {
  const LeafRenderObjectWidget({super.key});
}

abstract class SingleChildRenderObjectWidget extends RenderObjectWidget {
  const SingleChildRenderObjectWidget({super.key, this.child});

  final Widget? child;
}

abstract class MultiChildRenderObjectWidget extends RenderObjectWidget {
  const MultiChildRenderObjectWidget({
    super.key,
    this.children = const <Widget>[],
  });

  final List<Widget> children;
}
