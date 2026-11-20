int lengthOf(String? text) {
  final int length = 'not a number';
  return text!.length + length;
}

int suppressed(String? text) {
  return text!.length; // ignore: assay/avoid_non_null_assertion
}
