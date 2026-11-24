import 'dart:async';

/// A point on a line.
class Point {
  @override
  String toString() => 'Point($this)';
}

/// A payment that failed.
class PaymentFailed implements Exception {}

/// A cart of a shop.
class Cart {}

/// The number of items from [seed].
Future<int> countOf(int seed) => Future.value(seed);

/// The number of items from [seed], or none where the payment failed.
Future<int> safeCountOf(int seed) async {
  try {
    await countOf(0);
    return countOf(seed);
  } on PaymentFailed {
    return 0;
  }
}

/// [cached] as a future.
Future<int> cachedOf(int? cached) => Future<int>.value(cached);

/// Completes [done] with what [work] gives.
void complete(Completer<int> done, int Function() work) {
  try {
    done.complete(work());
  } on PaymentFailed catch (error) {
    done.completeError(error);
  }
}

/// [counts] as text.
String countsText(Stream<int> counts) => 'Counts: $counts';

/// The seed of the counts.
int seedOf() => 1;

/// The seed as text.
String seedText() => 'Seed: $seedOf';

/// [cart] as text.
String cartText(Cart cart) => cart.toString();

/// Pays, which fails.
void pay() => throw PaymentFailed();

/// A greeting of [name].
String greetingOf(String? name) => 'Hello, $name';

/// The count that [pending] gives in the end.
Future<int> flattened(Future<Future<int>> pending) async => await pending;

/// Counts again after [delay].
Timer recount(Duration delay) => Timer(delay, () async => await countOf(1));
