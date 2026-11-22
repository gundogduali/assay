import '../foundation/key.dart';
import 'framework.dart';
import 'scroll_controller.dart';

typedef NullableIndexedWidgetBuilder =
    Widget? Function(BuildContext context, int index);

abstract class ScrollView extends StatelessWidget {
  const ScrollView({super.key, this.controller, this.shrinkWrap = false});

  final ScrollController? controller;

  final bool shrinkWrap;

  @override
  external Widget build(BuildContext context);
}

class CustomScrollView extends ScrollView {
  const CustomScrollView({
    super.key,
    super.controller,
    super.shrinkWrap,
    this.slivers = const <Widget>[],
  });

  final List<Widget> slivers;
}

class ListView extends ScrollView {
  external ListView({
    Key? key,
    ScrollController? controller,
    bool shrinkWrap = false,
    List<Widget> children = const <Widget>[],
  });

  external ListView.builder({
    Key? key,
    ScrollController? controller,
    bool shrinkWrap = false,
    required NullableIndexedWidgetBuilder itemBuilder,
    int? itemCount,
  });
}

class GridView extends ScrollView {
  external GridView.count({
    Key? key,
    ScrollController? controller,
    bool shrinkWrap = false,
    required int crossAxisCount,
    List<Widget> children = const <Widget>[],
  });
}
