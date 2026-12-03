import '../foundation/basic_types.dart';
import '../widgets/editable_text.dart';
import '../widgets/framework.dart';

class CupertinoTextField extends StatefulWidget {
  const CupertinoTextField({
    super.key,
    this.controller,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController? controller;

  final ValueChanged<String>? onChanged;

  final ValueChanged<String>? onSubmitted;

  @override
  external State<CupertinoTextField> createState();
}
