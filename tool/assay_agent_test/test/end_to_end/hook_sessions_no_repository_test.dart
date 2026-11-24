/// The sessions of Claude Code that are played alike in no repository and
/// in a throwaway repository, played here in no repository, where the
/// changed files are those of the session ledger. See
/// `../support/hook_sessions.dart` for what the tests of the hooks are and
/// how their files share them.
@Tags(['slow', 'end_to_end'])
library;

import 'package:test/test.dart';

import '../support/hook_sessions.dart';
import '../support/plugin_runs.dart';

void main() {
  final runs = PluginRuns();

  sessionsGroup(
    inRepository: false,
    tests: () => sessionsAlike(runs, inRepository: false),
  );
}
