import '../foundation/basic_types.dart';
import '../widgets/editable_text.dart';
import '../widgets/focus_manager.dart';
import '../widgets/framework.dart';

typedef FormFieldValidator<T> = String? Function(T? value);

typedef FormFieldSetter<T> = void Function(T? newValue);

class TextField extends StatefulWidget {
  const TextField({
    super.key,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.onEditingComplete,
    this.onTap,
    this.readOnly = false,
    this.enabled,
  });

  final TextEditingController? controller;

  final FocusNode? focusNode;

  final ValueChanged<String>? onChanged;

  final ValueChanged<String>? onSubmitted;

  final VoidCallback? onEditingComplete;

  final VoidCallback? onTap;

  final bool readOnly;

  final bool? enabled;

  @override
  external State<TextField> createState();
}

class TextFormField extends StatefulWidget {
  const TextFormField({
    super.key,
    this.controller,
    this.initialValue,
    this.focusNode,
    this.onChanged,
    this.onFieldSubmitted,
    this.onSaved,
    this.validator,
    this.onTap,
    this.readOnly = false,
    this.enabled,
  });

  final TextEditingController? controller;

  final String? initialValue;

  final FocusNode? focusNode;

  final ValueChanged<String>? onChanged;

  final ValueChanged<String>? onFieldSubmitted;

  final FormFieldSetter<String>? onSaved;

  final FormFieldValidator<String>? validator;

  final VoidCallback? onTap;

  final bool readOnly;

  final bool? enabled;

  @override
  external State<TextFormField> createState();
}
