/// A stand-in for the library of a test framework: declarations only.
library;

/// Declares a group of tests.
void group(Object description, void Function() body) {}

/// Declares a test.
void test(Object description, dynamic Function() body) {}

/// Asserts that [actual] matches [matcher].
void expect(Object? actual, Object? matcher) {}

/// Lets what waits in the event queue run.
Future<void> pumpEventQueue({int times = 20}) async {}
