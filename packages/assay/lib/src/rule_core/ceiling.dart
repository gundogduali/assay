import 'package:meta/meta.dart';

/// A ceiling on a measured share: the largest percent of a whole that the
/// share may reach and not pass, a number from 0 to 100, whole or not, or
/// no ceiling at all.
///
/// It is the counterpart of a threshold, which a share must reach.
@immutable
final class Ceiling {
  /// Creates the ceiling [most]: a share of [most] percent or less stays
  /// under it.
  const Ceiling(num this.most);

  /// Creates the ceiling that is none: nothing is asked of a share.
  const Ceiling.none() : most = null;

  /// The largest percent a share may reach, or `null` when there is no
  /// ceiling.
  final num? most;

  /// The ceiling as a configuration writes it: its number, or `null` when
  /// there is none.
  Object? toJson() => most;

  @override
  bool operator ==(Object other) => other is Ceiling && other.most == most;

  @override
  int get hashCode => most.hashCode;

  @override
  String toString() => most?.toString() ?? 'no ceiling';
}
