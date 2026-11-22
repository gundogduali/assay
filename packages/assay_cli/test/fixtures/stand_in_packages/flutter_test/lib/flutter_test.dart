/// A stand-in for the testing library of Flutter: declarations only.
library;

/// What a widget test drives the widgets with.
class WidgetTester {
  /// Builds [widget].
  Future<void> pumpWidget(Object widget) async {}
}

/// Declares a group of tests.
void group(Object description, void Function() body) {}

/// Declares a test.
void test(Object description, dynamic Function() body) {}

/// Declares a widget test.
void testWidgets(
  String description,
  Future<void> Function(WidgetTester tester) callback,
) {}

/// Asserts that [actual] matches [matcher].
void expect(Object? actual, Object? matcher) {}
