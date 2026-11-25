import 'package:meta/meta.dart';

/// A threshold on a measured share: the least percent of a whole that the
/// share must reach, a number from 0 to 100, whole or not, or no threshold
/// at all.
@immutable
final class Threshold {
  /// Creates the threshold [least]: a share of [least] percent or more
  /// reaches it.
  const Threshold(num this.least);

  /// Creates the threshold that is none: nothing is asked of a share.
  const Threshold.none() : least = null;

  /// The least percent a share must reach, or `null` when there is no
  /// threshold.
  final num? least;

  /// The threshold as a configuration writes it: its number, or `null` when
  /// there is none.
  Object? toJson() => least;

  @override
  bool operator ==(Object other) => other is Threshold && other.least == least;

  @override
  int get hashCode => least.hashCode;

  @override
  String toString() => least?.toString() ?? 'no threshold';
}
