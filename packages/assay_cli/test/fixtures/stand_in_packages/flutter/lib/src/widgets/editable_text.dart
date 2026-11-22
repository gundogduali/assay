import '../foundation/change_notifier.dart';
import '../services/text_input.dart';

class TextEditingController extends ValueNotifier<TextEditingValue> {
  external TextEditingController({String? text});

  external TextEditingController.fromValue(TextEditingValue? value);

  external String get text;

  external set text(String newText);

  external void clear();
}
