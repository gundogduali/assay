/// The number [text] holds, or 0.
int parsed(String text) {
  try {
    return int.parse(text);
  } catch (error) {
    return 0;
  }
}

/// What is not written yet.
int notYet() => throw UnimplementedError();

/// What [paid] says of an order.
String status({required bool paid}) {
  if (paid) {
    return 'Paid';
  } else {
    return 'Paid';
  }
}

// ignore: assay/avoid_dynamic
dynamic raw(String text) => text;

/// How many [counts] add up to.
int total(List<int> counts) {
  var sum = 0;
  // sum = counts.first;
  for (final count in counts) {
    sum += count;
  }
  return sum;
}

/// The label of [code]; [unused] is not read.
String labelOf(String code, int unused) => code;
