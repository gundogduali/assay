/// A program that observes a session, for the test of commands that
/// observe one at the same time:
///
///     dart test/support/session_observer.dart \
///         <root> <session> <time> <ready> <go>
///
/// It creates the file `<ready>` when it runs, waits for the file `<go>`,
/// then records that the session is observed at `<time>`, with a mark that
/// names the time, and prints the time the session was first observed at
/// and the path of its mark.
library;

import 'dart:io';

import 'package:assay_agent/assay_agent.dart';

import 'fake_marker.dart';

Future<void> main(List<String> arguments) async {
  final [root, session, time, ready, go] = arguments;
  File(ready).createSync();
  while (!File(go).existsSync()) {
    sleep(const Duration(milliseconds: 2));
  }
  final observation = await observeSession(
    projectRoot: root,
    session: session,
    by: SessionObserver.afterEdit,
    means: ObservationMeans(
      marker: FakeMarker(label: time),
      now: () => DateTime.parse(time),
    ),
  );
  stdout.writeln(
    '${observation.firstObserved.toIso8601String()} '
    '${observation.mark?.path}',
  );
}
