import 'inline_span.dart';

class TextSpan extends InlineSpan {
  const TextSpan({this.text, this.children, this.semanticsLabel});

  final String? text;

  final List<InlineSpan>? children;

  final String? semanticsLabel;
}
