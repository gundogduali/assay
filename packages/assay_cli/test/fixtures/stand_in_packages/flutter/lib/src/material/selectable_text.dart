import '../painting/text_span.dart';
import '../widgets/framework.dart';

class SelectableText extends StatefulWidget {
  const SelectableText(String this.data, {super.key, this.maxLines})
    : textSpan = null;

  const SelectableText.rich(TextSpan this.textSpan, {super.key, this.maxLines})
    : data = null;

  final String? data;

  final TextSpan? textSpan;

  final int? maxLines;

  @override
  external State<SelectableText> createState();
}
