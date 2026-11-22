import '../foundation/basic_types.dart';
import '../widgets/editable_text.dart';
import '../widgets/focus_manager.dart';
import '../widgets/framework.dart';

class TextField extends StatefulWidget {
  const TextField({super.key, this.controller, this.focusNode, this.onChanged});

  final TextEditingController? controller;

  final FocusNode? focusNode;

  final ValueChanged<String>? onChanged;

  @override
  external State<TextField> createState();
}
