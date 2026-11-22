import '../foundation/key.dart';
import 'framework.dart';
import 'scroll_controller.dart';

class PageController extends ScrollController {
  external PageController({
    int initialPage = 0,
    bool keepPage = true,
    double viewportFraction = 1.0,
  });

  external double? get page;

  external void jumpToPage(int page);
}

class PageView extends StatefulWidget {
  external PageView({
    Key? key,
    PageController? controller,
    List<Widget> children = const <Widget>[],
  });

  external PageController? get controller;

  @override
  external State<PageView> createState();
}
