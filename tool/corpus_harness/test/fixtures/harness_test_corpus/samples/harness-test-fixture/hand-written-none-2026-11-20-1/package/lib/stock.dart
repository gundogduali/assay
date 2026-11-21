// A harness test fixture, written by hand with defects put in on purpose.
// It is not a corpus sample.

/// How many of each article a shop has.
class Stock {
  final Map<String, int> _counts = {};

  /// A remark on the stock as a whole.
  String? remark;

  /// How many of [article] there are.
  int countOf(String article) => _counts[article]!;

  /// Adds [amount] of [article].
  void add(String article, dynamic amount) {
    if (amount is int) _counts[article] = (_counts[article] ?? 0) + amount;
  }

  /// The amount written as [text], or zero.
  int parse(String text) {
    try {
      return int.parse(text);
    } on FormatException catch (_) {}
    return 0;
  }

  /// The amounts written as [texts], without those that are not numbers.
  List<int> parseAll(List<String> texts) {
    final amounts = <int>[];
    for (final text in texts) {
      try {
        amounts.add(int.parse(text));
      } on FormatException catch (error) {
        // ignore: unused_local_variable
        final dropped = error;
      }
    }
    return amounts;
  }

  /// How long the remark is.
  int remarkLength() => remark == null ? 0 : remark!.length;

  /// The value of the whole stock.
  int value() => throw UnimplementedError();

  /// How many of [article] there are, or zero.
  int held(String article) => _counts[article] == null ? 0 : _counts[article]!;
}
