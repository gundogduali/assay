class TextEditingValue {
  const TextEditingValue({this.text = ''});

  static const TextEditingValue empty = TextEditingValue();

  final String text;
}
