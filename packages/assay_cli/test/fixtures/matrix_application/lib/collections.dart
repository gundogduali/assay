import 'dart:convert';

/// [name] without the spaces around it, which it keeps.
String trimmed(String name) {
  name.trim();
  return name;
}

/// The rate that [text] holds.
double rateOf(String text) =>
    (jsonDecode(text) as Map<String, Object?>)['rate'] as double;

/// The label at [row] and [column] of [labels].
String? labelAt(Map<List<int>, String> labels, int row, int column) =>
    labels[[row, column]];

/// [scores] from the lowest to the highest.
List<int> ranked(List<int> scores) => scores..sort();

/// The checks of collections, for the application to name.
List<Object> get collectionCode => [trimmed, rateOf, labelAt, ranked];
