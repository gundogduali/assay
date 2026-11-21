import 'package:meta/meta.dart';

/// The session's record of what the gate has handed to the agent: the
/// fingerprints of the violations, and the identities of what else it
/// delivered.
///
/// A gate that passes hands over only what is not in the record. The record
/// only grows: what was delivered once in a session is not delivered again
/// by a passing gate, also when it was gone in between.
@immutable
final class DeliveredRecord {
  /// Creates the record of the [keys] delivered.
  DeliveredRecord(Iterable<String> keys) : keys = Set.unmodifiable(keys);

  /// The record of a session in which nothing was delivered yet.
  static final DeliveredRecord empty = DeliveredRecord(const []);

  /// What was delivered: the published form of the fingerprint of a
  /// violation, and for anything else the kind and the identity of it.
  final Set<String> keys;

  /// Whether what [key] stands for was delivered.
  bool contains(String key) => keys.contains(key);

  /// This record with [delivered] added.
  DeliveredRecord adding(Iterable<String> delivered) =>
      DeliveredRecord({...keys, ...delivered});

  @override
  bool operator ==(Object other) =>
      other is DeliveredRecord &&
      other.keys.length == keys.length &&
      other.keys.containsAll(keys);

  @override
  int get hashCode => Object.hashAllUnordered(keys);

  @override
  String toString() => 'DeliveredRecord(${keys.length} delivered)';
}
