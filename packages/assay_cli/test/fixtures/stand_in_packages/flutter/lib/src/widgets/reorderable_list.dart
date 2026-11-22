import 'framework.dart';
import 'scroll_controller.dart';

typedef ReorderCallback = void Function(int oldIndex, int newIndex);

class ReorderableList extends StatefulWidget {
  const ReorderableList({
    super.key,
    required this.itemBuilder,
    required this.itemCount,
    required this.onReorder,
    this.controller,
    this.shrinkWrap = false,
  });

  final Widget Function(BuildContext context, int index) itemBuilder;

  final int itemCount;

  final ReorderCallback onReorder;

  final ScrollController? controller;

  final bool shrinkWrap;

  @override
  external State<ReorderableList> createState();
}
