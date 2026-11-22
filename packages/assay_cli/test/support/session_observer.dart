/// A program that observes a session, for the test of commands that
/// observe one at the same time:
///
///     dart test/support/session_observer.dart \
///         <root> <session> <time> <ready> <go>
///
/// It creates the file `<ready>` when it runs, waits for the file `<go>`,
/// then records that the session is observed at `<time>` and prints the
/// time the session was first observed at.
library;

import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';

void main(List<String> arguments) {
  final [root, session, time, ready, go] = arguments;
  File(ready).createSync();
  while (!File(go).existsSync()) {
    sleep(const Duration(milliseconds: 2));
  }
  final observation = observeSession(
    projectRoot: root,
    session: session,
    by: SessionObserver.afterEdit,
    means: ObservationMeans(
      configurationMark: () =>
          ConfigurationMark.taken(Project(root), ruleRegistry),
      now: () => DateTime.parse(time),
    ),
  );
  stdout.writeln(observation.firstObserved.toIso8601String());
}
