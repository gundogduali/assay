/// A stand-in for the cloud_firestore library: declarations only.
library;

/// A point in time as the store keeps it.
final class Timestamp {
  /// Creates the point in time [seconds] after the epoch.
  const Timestamp(this.seconds);

  /// The seconds after the epoch.
  final int seconds;
}
