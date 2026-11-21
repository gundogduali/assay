import 'package:assay_cli/src/session/session_store.dart';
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

  /// The record that the per-session store keeps in [state], the state of
  /// a session; empty for a session in which nothing was delivered yet.
  ///
  /// Throws a [SessionStoreException] when the entry is not a record.
  factory DeliveredRecord.of(SessionState state) => switch (state[entry]) {
    null => empty,
    final List<Object?> keys when keys.every((key) => key is String) =>
      DeliveredRecord(keys.cast<String>()),
    _ => throw SessionStoreException(
      'The entry `$entry` of the session `${state.session}` in the '
      'per-session store is not a record of what was delivered.',
    ),
  };

  /// The record of a session in which nothing was delivered yet.
  static final DeliveredRecord empty = DeliveredRecord(const []);

  /// The name of the entry of the per-session store that holds the record.
  static const entry = 'delivered';

  /// What was delivered: the published form of the fingerprint of a
  /// violation, and for anything else the kind and the identity of it.
  final Set<String> keys;

  /// Whether what [key] stands for was delivered.
  bool contains(String key) => keys.contains(key);

  /// This record with [delivered] added.
  DeliveredRecord adding(Iterable<String> delivered) =>
      DeliveredRecord({...keys, ...delivered});

  /// [state], the state of a session in the per-session store, with this
  /// record added to the record it holds. What another gate run of the
  /// session stored in the meantime stays: the record only grows.
  ///
  /// It is what a gate run hands to [SessionStore.update].
  SessionState storedIn(SessionState state) => state.withEntry(
    entry,
    {...DeliveredRecord.of(state).keys, ...keys}.toList()..sort(),
  );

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
