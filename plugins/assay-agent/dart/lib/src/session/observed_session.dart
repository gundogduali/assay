import 'package:assay_agent/src/session/project_marker.dart';
import 'package:assay_agent/src/session/session_observation.dart';

/// A session whose change the gate judges: its identifier, and what the
/// per-session store holds of the moment it was first observed.
final class ObservedSession {
  /// Creates the session with the identifier [id] that [observation] is
  /// the observation of.
  const ObservedSession(this.id, this.observation);

  /// The means with which the gate at turn end observes a session that it
  /// sees first, with [marker] taking the mark and [now] as its clock: the
  /// mark with the results of the cross-file checks, taken as the hook at
  /// session start takes it.
  static ObservationMeans meansAtTurnEnd(
    ProjectMarker marker, {
    required DateTime Function() now,
  }) => ObservationMeans(marker: marker, crossFile: true, now: now);

  /// The identifier the agent gives the session.
  final String id;

  /// The moment the session was first observed.
  final SessionObservation observation;
}
