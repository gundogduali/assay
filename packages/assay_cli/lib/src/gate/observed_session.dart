import 'package:assay/assay.dart';
import 'package:assay_cli/src/changes/git_program.dart';
import 'package:assay_cli/src/gate/whole_project_pass.dart';
import 'package:assay_cli/src/ledger/configuration_mark.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/session/session_observation.dart';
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

  /// The identifier the agent gives the session.
  final String id;

  /// The moment the session was first observed.
  final SessionObservation observation;
}
