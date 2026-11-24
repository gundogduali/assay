/// What a value read from a JSON text is taken as, for the tests that look
/// into one: each function gives the value in the type the test expects
/// there and fails the test, with the value, when it is of another type or
/// missing.
library;

import 'package:test/test.dart';

/// The whole number that [value] is.
int jsonInt(Object? value) => switch (value) {
  final int number => number,
  _ => fail('Not a whole number: $value'),
};
