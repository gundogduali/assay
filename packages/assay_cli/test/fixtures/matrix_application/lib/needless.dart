/// A tone, written with brackets it does not need.
enum Tone { soft(), loud }

/// A class that says what every class does.
class Plain extends Object {
  /// Creates the plain object.
  Plain() : super();
}

/// [apply] called through its call method.
int applied(int Function(int) apply) => apply.call(1);

/// [value] read back out of a list.
int firstOf(int value) => [value].first;

/// Whether [a] and [b] are the same text.
bool sameText(String a, String b) => a.compareTo(b) == 0;

/// Whether [a] and [b] differ.
bool differ(int a, int b) => !(a == b);

/// [names] as texts.
Iterable<String> texts(List<String> names) => names.whereType<String>();

/// [names] as a list of texts.
List<String> listed(List<String> names) => names.cast<String>();

/// [values] added to [into].
void walked(List<int> values, List<int> into) {
  for (final value in values) {
    into.add(value);
    continue;
  }
  final length = values.length;
  final copied = length;
  into.add(copied);
  return;
}

/// [value] added to [into] unless it is below zero.
void kept(int value, List<int> into) {
  if (value < 0) {
    return;
  } else {
    into.add(value);
  }
}

/// [load] run, its state errors let through.
Future<void> loaded(Future<void> Function() load) async {
  try {
    await load();
  } on StateError {
    rethrow;
  }
}

/// The needless code, for the application to name.
List<Object> get needlessCode => [
  [Tone.soft, Tone.loud, Plain.new, applied, firstOf, sameText, differ],
  [texts, listed, walked, kept, loaded],
];
