/// A shade of a colour.
enum Shade { light, dark }

/// Whether any of [sizes] is above one.
bool anyAbove(List<int> sizes) => sizes.where((size) => size > 1).isNotEmpty;

/// A copy of [sizes].
List<int> copied(List<int> sizes) => List.from(sizes);

/// [sizes] with [extra] after them.
List<int> joined(List<int> sizes, List<int>? extra) => [
  ...sizes,
  if (extra != null) ...extra,
];

/// How long [name] is, where there is one.
int sizeOf(String? name) {
  if (name case != null) return name.length;
  return 0;
}

/// Whether [value] is a whole number.
int wholeOf(Object value) => switch (value) {
  int() => 1,
  Object _ => 0,
};

/// The name of [shade].
String nameOf(Shade shade) {
  var name = 'none';
  if (shade == Shade.light) {
    name = 'light';
  } else if (shade == Shade.dark) {
    name = 'dark';
  }
  return name;
}

class _Pair {
  _Pair(this.first, this.second);

  final int first;
  final int second;
}

class _Refused implements Exception {
  @override
  String toString() => 'refused';
}

/// The first of one pair and the second of another.
int paired() => _Pair(0, 1).first + _Pair(1, 0).second;

/// Refuses whatever it is asked.
void refuse() => throw _Refused();

/// The code of patterns, for the application to name.
List<Object> get patternsCode => [
  [anyAbove, copied, joined, sizeOf, wholeOf, nameOf, paired, refuse],
];
