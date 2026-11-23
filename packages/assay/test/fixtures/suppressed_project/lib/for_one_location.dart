// The prefixed form names the rule of assay.
// ignore: assay/avoid_non_null_assertion
int prefixed(String? text) => text!.length;

// The name alone names the rule of assay as well, as it names an SDK lint.
// ignore: avoid_non_null_assertion
int unprefixed(String? text) => text!.length;

// A rule of assay is a lint, whatever its tier.
// ignore: type=lint
int lints(String? text) => text!.length;

// A blocking rule reports at warning severity and is still no warning here.
// ignore: type=warning, type=hint
int warningsAndHints(String? text) => text!.length;

int amongOthers(String? text) {
  // The name alone, in any case, among other codes, at the end of its line.
  return text!.length; // ignore: dead_code, Avoid_Non_Null_Assertion
}

// The name alone silences the line below it and no other.
// ignore: avoid_non_null_assertion
int below(String? text) => text!.length;
int notBelow(String? text) => text!.length;
