import 'package:assay_cli/src/session/session_observation.dart';
import 'package:meta/meta.dart';

/// A session whose change the gate judges: its identifier, and what the
/// per-session store holds of the moment it was first observed.
@immutable
final class ObservedSession {
  /// Creates the session with the identifier [id] that [observation] is
  /// the observation of.
  const ObservedSession(this.id, this.observation);

  /// The identifier the agent gives the session.
  final String id;

  /// The moment the session was first observed.
  final SessionObservation observation;
}
