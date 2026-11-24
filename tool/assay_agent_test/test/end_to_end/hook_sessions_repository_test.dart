/// The sessions of Claude Code played in a throwaway repository, where the
/// changed files are what differs from the mark of the session: those that
/// are played alike in no repository, and the one that only a repository
/// shows. See `../support/hook_sessions.dart` for what the tests of the
/// hooks are and how their files share them.
@Tags(['slow', 'end_to_end'])
library;

import 'package:test/test.dart';

import '../support/hook_sessions.dart';
import '../support/plugin_runs.dart';
import '../support/turn_end_answers.dart';

void main() {
  final runs = PluginRuns();

  sessionsGroup(
    inRepository: true,
    tests: () {
      sessionsAlike(runs, inRepository: true);

      // Only in a repository does the gate see a change that no hook saw:
      // there the changed files are what differs from the mark of the
      // session.
      test(
        'every file that differs from the mark of the session is a changed '
        'file, whoever changed it: a file that a person left uncommitted '
        'before the session blocks the agent, and so does a file that the '
        'agent wrote with a shell command and committed, which no hook saw',
        () async {
          final project = await setUpHookedProject(runs, inRepository: true);
          final repository =
              project.repository ?? fail('The project is in no repository.');
          // What a person changed before the session, and did not commit.
          project.write('lib/draft.dart', assertion);
          final session = project.session('whoever');

          await session.start();
          await session.write(
            'lib/feature.dart',
            'int thrice(int value) => value + value + value;\n',
          );
          final heldForTheDraft = await session.turnEnd();
          project
            ..write('lib/draft.dart', assertionFixed)
            ..write('lib/committed.dart', unawaitedSave);
          repository.commit('A commit of the agent');
          final heldForTheCommit = await session.turnEnd(
            alreadyContinuing: true,
          );
          project.write(
            'lib/committed.dart',
            unawaitedSave.replaceFirst('  save();', '  await save();'),
          );
          repository.commit('Another commit of the agent');
          final released = await session.turnEnd(alreadyContinuing: true);

          expect(
            heldForTheDraft,
            blocksWith(
              allOf(
                startsWith(
                  gateHead('FAIL', '1 blocking, 0 advisory, 2 changed files'),
                ),
                contains('lib/draft.dart\n  1:35 avoid_non_null_assertion: '),
              ),
            ),
          );
          expect(
            heldForTheCommit,
            blocksWith(
              allOf(
                startsWith(
                  gateHead('FAIL', '1 blocking, 0 advisory, 3 changed files'),
                ),
                contains('lib/committed.dart\n  4:3 unawaited_futures [sdk]: '),
                isNot(contains('lib/draft.dart')),
              ),
            ),
          );
          expect(released, letsTheAgentStopWithoutAWord);
        },
      );
    },
  );
}
