/// How far a value may go here.
const limit = 3;

/// A value that is stored.
class Stored {
  /// Creates the value [value].
  const Stored(this.value);

  /// The value.
  final int value;

  /// How far the value may go.
  int get limit => value + value;
}

/// A value that is always zero, whatever it is given.
class Zero extends Stored {
  /// Creates the value, whose [value] nothing reads.
  const Zero(super.value);

  @override
  int get value => 0;

  /// Whether the value is in reach, by the limit of this file.
  bool get inReach => value < limit;
}

/// A cache that nothing fills.
class Cache {
  int? _hits;

  /// How often the cache was hit.
  int get hits => _hits ?? 0;
}

/// The words of a text.
extension Words on String {
  /// Whether the text is empty, which the text answers itself.
  bool get isEmpty => trim().length > 1;
}
