import 'package:meta/meta.dart';

/// A limit on a measured value: the largest whole number the value may
/// have, or no limit at all.
@immutable
final class Limit {
  /// Creates the limit [max]: a value may reach it and not pass it.
  const Limit(int this.max);

  /// Creates the limit that is none: no value is over it.
  const Limit.none() : max = null;

  /// The largest value that is not over the limit, or `null` when there is
  /// no limit.
  final int? max;

  /// Whether [value] is over the limit. A value equal to [max] is not.
  bool isPassedBy(int value) {
    final max = this.max;
    return max != null && value > max;
  }

  /// The limit as a configuration writes it: its number, or `null` when
  /// there is no limit.
  Object? toJson() => max;

  @override
  bool operator ==(Object other) => other is Limit && other.max == max;

  @override
  int get hashCode => max.hashCode;

  @override
  String toString() => max?.toString() ?? 'no limit';
}
