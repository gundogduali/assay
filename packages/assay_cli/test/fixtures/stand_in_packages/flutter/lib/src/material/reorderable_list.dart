import '../foundation/key.dart';
import '../widgets/framework.dart';
import '../widgets/reorderable_list.dart';
import '../widgets/scroll_controller.dart';

class ReorderableListView extends StatefulWidget {
  external ReorderableListView({
    Key? key,
    required List<Widget> children,
    required ReorderCallback onReorder,
    ScrollController? scrollController,
    bool shrinkWrap = false,
  });

  external bool get shrinkWrap;

  @override
  external State<ReorderableListView> createState();
}
