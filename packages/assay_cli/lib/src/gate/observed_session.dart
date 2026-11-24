import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/gate/gate_run.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/mark/configuration_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/session/session_observation.dart';
import 'package:assay_cli/src/session/session_store.dart';
import 'package:meta/meta.dart';

/// A session whose change the gate judges: its identifier, and what the
/// per-session store holds of the moment it was first observed.
@immutable
final class ObservedSession {
  /// Creates the session with the identifier [id] that [observation] is
  /// the observation of.
  const ObservedSession(this.id, this.observation);

  /// The means with which the gate at turn end observes a session of
  /// [project] that it sees first, judging with [rules], with [now] as its
  /// clock and [git] as how git is run: the marks of the configuration and
  /// of the cross-file checks, taken as the hook at session start takes
  /// them.
  static ObservationMeans meansAtTurnEnd(
    Project project,
    RuleRegistry rules, {
    required DateTime Function() now,
    required GitProgram git,
  }) => ObservationMeans(
    configurationMark: () => ConfigurationMark.taken(project, rules),
    takeCrossFileMark: () => WholeProjectPass.standingIn(project, rules),
    isSource: () => project.sourceUnder(project.readConfiguration(rules)),
    now: now,
    git: git,
  );

  /// The session of [project] whose change is judged, with the moment it
  /// was first observed: [session], or without one the most recently
  /// observed session; `null` when there is none.
  ///
  /// The turn-end hook of an agent, [toAgent], observes the session here as
  /// the other hooks do, with the [means] it gives. A run by hand starts
  /// none.
  ///
  /// Throws an [UnknownSession] when a run by hand is given a [session]
  /// that was never observed.
  static Future<ObservedSession?> judgedIn(
    Project project,
    String? session, {
    required bool toAgent,
    required ObservationMeans Function() means,
  }) async {
    final judged = session ?? mostRecentlyObservedSession(project.root);
    if (judged == null) return null;
    final observation = toAgent
        ? await observeSessionWithCrossFileMark(
            projectRoot: project.root,
            session: judged,
            by: SessionObserver.turnEnd,
            means: means(),
          )
        // A run by hand starts no session: one that it named and that no
        // hook has observed would be a session with no change in it, which
        // passes, and would be the most recently observed one from then on.
        : SessionObservation.of(SessionStore(project.root).read(judged)) ??
              (throw UnknownSession(
                judged,
                known: knownSessions(project.root),
              ));
    return ObservedSession(judged, observation);
  }

  /// The identifier the agent gives the session.
  final String id;

  /// The moment the session was first observed.
  final SessionObservation observation;
}
