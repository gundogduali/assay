int justified(String? text) {
  // The caller has already tested the text for null.
  // ignore: assay/avoid_non_null_assertion
  return text!.length;
}

int atTheEndOfTheLine(String? text) {
  return text!.length; // ignore: assay/avoid_non_null_assertion
}

int ofAnotherPlugin(String? text) {
  // The prefix of another plugin does not name a rule of assay.
  // ignore: other_plugin/avoid_non_null_assertion
  return text!.length;
}

int onAnotherLine(String? text) {
  // ignore: assay/avoid_non_null_assertion

  return text!.length;
}
