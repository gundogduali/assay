/// What a value read from a JSON text is taken as, for the tests that look
/// into one: each function gives the value in the type the test expects
/// there and fails the test, with the value, when it is of another type or
/// missing.
library;

import 'package:test/test.dart';

/// The JSON object that [value] is.
Map<String, Object?> jsonObject(Object? value) => switch (value) {
  final Map<String, Object?> object => object,
  _ => fail('Not a JSON object: $value'),
};

/// The JSON list that [value] is.
List<Object?> jsonList(Object? value) => switch (value) {
  final List<Object?> list => list,
  _ => fail('Not a JSON list: $value'),
};

/// The JSON list [value] as a list of JSON objects: the same list, so that
/// what is added to it or removed from it is added to or removed from
/// [value].
List<Map<String, Object?>> jsonObjects(Object? value) => jsonList(value).cast();

/// The text that [value] is.
String jsonText(Object? value) => switch (value) {
  final String text => text,
  _ => fail('Not a text: $value'),
};

/// The whole number that [value] is.
int jsonInt(Object? value) => switch (value) {
  final int number => number,
  _ => fail('Not a whole number: $value'),
};

/// The number that [value] is.
num jsonNumber(Object? value) => switch (value) {
  final num number => number,
  _ => fail('Not a number: $value'),
};

/// The truth value that [value] is.
bool jsonBool(Object? value) => switch (value) {
  final bool truth => truth,
  _ => fail('Not a truth value: $value'),
};
