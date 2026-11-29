/// Sessions of Codex played end to end through the agent plugin, with
/// nothing faked: each hook is the command that the plugin's hooks file
/// for Codex holds, with the plugin's root and data directory written in
/// place of their names as Codex writes them, run by sh in the project
/// root, the directory the session works in, with the variables Codex
/// gives a hook of a plugin and a sample of its hook input on standard
/// input; each edit of the agent is one patch of Codex's edit tool
/// `apply_patch`, applied to the project as Codex applies it; and the
/// answer at turn end is read as strictly as Codex reads it. The project,
/// the program assay, both engines and the analysis servers are those of
/// the sessions of Claude Code: see `../support/hook_sessions.dart`, and
/// `../support/agent_dialect.dart` for what differs between the agents.
@Tags(['slow', 'end_to_end'])
library;

import 'package:assay_agent/assay_agent.dart'
    show SessionLedger, SessionStore, ledgerChanges;
import 'package:test/test.dart';

import '../support/agent_dialect.dart';
import '../support/codex_patch.dart';
import '../support/files.dart';
import '../support/hook_sessions.dart';
import '../support/played_session.dart';
import '../support/plugin_runs.dart';
import '../support/turn_end_answers.dart';

/// The identifier Codex gives the session [number] of the tests: a UUID.
String _session(int number) =>
    '019ac3f2-7d41-7c80-9e15-${'$number'.padLeft(12, '0')}';

/// A Dart file whose one blocking violation an older suppression with a
/// justification suppresses.
const _suppressed =
    '// The caller has checked the text.\n$assertionSuppression$assertion';

/// [_suppressed] with a function after it.
const _updated = '$_suppressed\nint sum(int a, int b) => a + b;\n';

/// [_suppressed] with another function after it.
const _moving = "$_suppressed\nString welcome() => 'hello';\n";

/// What the session ledger of the session [session] in [project] says of
/// each file: what it was before the session first touched it, as the
/// list of changes that the turn end hands the gate gives it.
Map<String, Object?> _ledgerOf(HookedProject project, String session) =>
    ledgerChanges(SessionLedger.of(SessionStore(project.root).read(session)));

void main() {
  final runs = PluginRuns(dialect: const CodexDialect());

  group('a session of Codex, played through the three hooks of the agent '
      'plugin as its hooks file for Codex wires them, with the real program '
      'and both engines:', () {
    _blockFixAndNews(runs);
    _newSuppression(runs);
    _oneLedgerPatch(runs);
    _movedWithANewSuppression(runs);
    _addedOverAFile(runs);
    _failedPatch(runs);
  }, testOn: posixShell);
}

void _blockFixAndNews(PluginRuns runs) {
  test('in a throwaway repository, a patch adds a blocking violation, and '
      'the turn end blocks the agent with the message of the gate as the '
      'reason, with which Codex continues the turn; a patch fixes it and '
      'adds an advisory violation, and the turn end lets the agent stop and '
      'shows the person the news alone; the next turn end in the same state '
      'says nothing', () async {
    final project = await setUpHookedProject(runs, inRepository: true);
    final id = _session(1);
    final session = project.session(id);

    await session.start();
    await session.write('lib/feature.dart', assertion);
    final blocked = await session.turnEnd();
    await session.patch(
      CodexPatch([
        UpdatedFile('lib/feature.dart', [
          PatchChunk(assertion, assertionFixed),
        ]),
        AddedFile('lib/retries.dart', mutableGlobal),
      ]),
    );
    final news = await session.turnEnd(alreadyContinuing: true);
    final sameState = await session.turnEnd();

    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(
            gateHead('FAIL', '1 blocking, 0 advisory, 1 changed file'),
          ),
          contains('lib/feature.dart\n  1:35 avoid_non_null_assertion: '),
          isNot(contains('lib/legacy.dart')),
          endsWith('\n\nFull report: ${reportOf(id)}'),
        ),
      ),
    );
    expect(project.read('lib/feature.dart'), assertionFixed);
    expect(
      news,
      letsTheAgentStopAndShowsThePerson(
        allOf(
          startsWith(
            gateHead('PASS', '0 blocking, 1 advisory, 2 changed files'),
          ),
          matches(
            RegExp(
              r'\n\nAdvisory violations in changed files \(1 new\) - '
              r'they do not fail the gate\n'
              r'lib/retries\.dart\n'
              r'  1:5 avoid_global_mutable_state: .+\n'
              r'    fix: .+\n',
            ),
          ),
          endsWith('\n\nFull report: ${reportOf(id)}'),
        ),
      ),
    );
    expect(sameState, letsTheAgentStopWithoutAWord);
  });
}

void _newSuppression(PluginRuns runs) {
  test('in a throwaway repository, a patch that adds a suppression with a '
      'justification to a file blocks the turn end, although the gate '
      'passes; the next turn end in the same state lets the agent stop and '
      'shows the person that the gate still fails', () async {
    final project = await setUpHookedProject(runs, inRepository: true);
    final id = _session(2);
    final session = project.session(id);
    const counts = '0 blocking, 0 advisory, 1 new suppression, 1 changed file';

    await session.start();
    await session.edit(
      'lib/clean.dart',
      replace: 'int twice',
      by: '$_suppressed\nint twice',
    );
    final blocked = await session.turnEnd();
    final sameState = await session.turnEnd(alreadyContinuing: true);

    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(gateHead('PASS - blocked: new suppressions (1)', counts)),
          contains(
            'New suppressions (1) - $suppressionsBlock\n'
            'lib/clean.dart\n'
            '  2 ignore: assay/avoid_non_null_assertion - justified\n',
          ),
        ),
      ),
    );
    expect(
      sameState,
      letsTheAgentStopAndShowsThePerson(stillFailing(counts, session: id)),
    );
  });
}

void _oneLedgerPatch(PluginRuns runs) {
  test('in no repository, with assay found by the environment variable '
      'ASSAY_COMMAND, one patch adds a file, updates another in two chunks, '
      'one of them by the lines of an older suppression, moves and edits a '
      'third, which holds an older suppression too, and deletes a fourth: '
      'the session ledger holds what each was before it, the moved file what '
      'it held at its old path, and the turn end judges the change from the '
      'ledger, blocking the agent for the violation the update added and not '
      'for either older suppression; a patch that fixes it lets the agent '
      'stop without a word', () async {
    final project = await runs.setUpProject('hooked_project', (root) {
      writeHookedProject(root);
      writeFile(root, 'lib/updated.dart', _updated);
      writeFile(root, 'lib/moved.dart', _moving);
      writeFile(root, 'lib/deleted.dart', "String farewell() => 'bye';\n");
    });
    final id = _session(3);
    final session = project.session(id, route: AssayRoute.bySetting);
    const added = 'int sizeOf(String? text) => text!.length;';

    await session.start();
    await session.patch(
      CodexPatch([
        AddedFile('lib/added.dart', "String added() => 'new';\n"),
        UpdatedFile('lib/updated.dart', [
          PatchChunk.replacing(
            _updated,
            replace: 'The caller has checked',
            by: 'Every caller checks',
          ),
          PatchChunk.replacing(
            _updated,
            replace: 'a + b;\n',
            by: 'a + b;\n\n$added\n',
          ),
        ]),
        UpdatedFile('lib/moved.dart', [
          PatchChunk.replacing(_moving, replace: 'welcome', by: 'greeting'),
        ], movedTo: 'lib/renamed.dart'),
        const DeletedFile('lib/deleted.dart'),
      ]),
    );
    final ledger = _ledgerOf(project, id);
    final blocked = await session.turnEnd();
    await session.edit(
      'lib/updated.dart',
      replace: added,
      by: 'int sizeOf(String? text) => text?.length ?? 0;',
    );
    final released = await session.turnEnd(alreadyContinuing: true);

    expect(ledger, {
      'changed': [
        {
          'path': 'lib/added.dart',
          'before': {'absent': true},
        },
        {
          'path': 'lib/deleted.dart',
          'before': {'unknown': true},
        },
        {
          'path': 'lib/moved.dart',
          'before': {'unknown': true},
        },
        {
          'path': 'lib/renamed.dart',
          'before': {'text': _moving},
        },
        {
          'path': 'lib/updated.dart',
          'before': {'text': _updated},
        },
      ],
    });
    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(
            gateHead('FAIL', '1 blocking, 0 advisory, 3 changed files'),
          ),
          contains('lib/updated.dart\n  7:33 avoid_non_null_assertion: '),
          isNot(contains('New suppressions')),
          endsWith('\n\nFull report: ${reportOf(id)}'),
        ),
      ),
    );
    expect(
      inOneLine(blocked.fullReport),
      matches(
        RegExp(
          'Changed files: from the list of changes at `[^`]+`, since the '
          r'mark at `\.dart_tool/assay_agent/marks/s-'
          '${RegExp.escape(id)}'
          r'\.[^`]+`, as the project is in no git repository\.',
        ),
      ),
    );
    expect(
      SessionStore(project.root).read(id)['assay'],
      containsPair('command', assayCommandSetting.split(' ')),
    );
    expect(released, letsTheAgentStopWithoutAWord);
  });
}

void _movedWithANewSuppression(PluginRuns runs) {
  test('in no repository, a patch that moves a file with an older '
      'suppression and adds a suppression to it blocks the turn end for the '
      'one it added alone; the next turn end in the same state lets the '
      'agent stop and shows the person that the gate still fails', () async {
    final project = await runs.setUpProject('hooked_project', (root) {
      writeHookedProject(root);
      writeFile(root, 'lib/standing.dart', _suppressed);
    });
    final id = _session(6);
    final session = project.session(id);
    const counts = '0 blocking, 0 advisory, 1 new suppression, 1 changed file';

    await session.start();
    await session.patch(
      CodexPatch([
        UpdatedFile('lib/standing.dart', [
          PatchChunk.replacing(
            _suppressed,
            replace: 'text!.length;\n',
            by:
                'text!.length;\n'
                '\n'
                '// The caller has checked this text too.\n'
                '${assertionSuppression}int sizeOf(String? text) => '
                'text!.length;\n',
          ),
        ], movedTo: 'lib/moved_here.dart'),
      ]),
    );
    final ledger = _ledgerOf(project, id);
    final blocked = await session.turnEnd();
    final sameState = await session.turnEnd(alreadyContinuing: true);

    expect(ledger, {
      'changed': [
        {
          'path': 'lib/moved_here.dart',
          'before': {'text': _suppressed},
        },
        {
          'path': 'lib/standing.dart',
          'before': {'unknown': true},
        },
      ],
    });
    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(gateHead('PASS - blocked: new suppressions (1)', counts)),
          contains(
            'New suppressions (1) - $suppressionsBlock\n'
            'lib/moved_here.dart\n'
            '  6 ignore: assay/avoid_non_null_assertion - justified\n',
          ),
        ),
      ),
    );
    expect(
      sameState,
      letsTheAgentStopAndShowsThePerson(stillFailing(counts, session: id)),
    );
  });
}

void _addedOverAFile(PluginRuns runs) {
  test('in no repository, a patch that adds a file where the person had '
      'one, which Codex writes over without telling, makes it a new file in '
      'the session ledger, as nothing tells the hook what it held: its older '
      'suppression counts as new and blocks the turn end, as the '
      'suppressions of a file written whole do under Claude Code; the next '
      'turn end in the same state lets the agent stop and shows the person '
      'that the gate still fails', () async {
    final project = await runs.setUpProject('hooked_project', (root) {
      writeHookedProject(root);
      writeFile(root, 'lib/standing.dart', _suppressed);
    });
    final id = _session(4);
    final session = project.session(id);
    const counts = '0 blocking, 0 advisory, 1 new suppression, 1 changed file';

    await session.start();
    await session.patch(CodexPatch([AddedFile('lib/standing.dart', _updated)]));
    final ledger = _ledgerOf(project, id);
    final blocked = await session.turnEnd();
    final sameState = await session.turnEnd(alreadyContinuing: true);

    expect(ledger, {
      'changed': [
        {
          'path': 'lib/standing.dart',
          'before': {'absent': true},
        },
      ],
    });
    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(gateHead('PASS - blocked: new suppressions (1)', counts)),
          contains(
            'New suppressions (1) - $suppressionsBlock\n'
            'lib/standing.dart\n'
            '  2 ignore: assay/avoid_non_null_assertion - justified\n',
          ),
        ),
      ),
    );
    expect(
      sameState,
      letsTheAgentStopAndShowsThePerson(stillFailing(counts, session: id)),
    );
  });
}

void _failedPatch(PluginRuns runs) {
  test(
    'in no repository, a patch that fails after its first hunk leaves '
    'that hunk applied and runs no hook after an edit, as Codex runs none '
    'after a tool that failed: the turn end does not judge the file the '
    'hunk added and lets the agent stop without a word; the patch tried '
    'again names the file, and the turn end blocks the agent for it',
    () async {
      final project = await setUpHookedProject(runs);
      final id = _session(5);
      final session = project.session(id);
      final patch = CodexPatch([
        AddedFile('lib/feature.dart', assertion),
        UpdatedFile('lib/clean.dart', [
          PatchChunk.replacing(
            project.read('lib/clean.dart'),
            replace: 'twice',
            by: 'doubled',
          ),
        ]),
      ]);

      await session.start();
      session.patchFailing(patch, applied: 1);
      final unjudged = await session.turnEnd();
      await session.patch(patch);
      final judged = await session.turnEnd();

      expect(project.read('lib/feature.dart'), assertion);
      expect(unjudged, letsTheAgentStopWithoutAWord);
      expect(
        judged,
        blocksWith(
          allOf(
            startsWith(
              gateHead('FAIL', '1 blocking, 0 advisory, 2 changed files'),
            ),
            contains('lib/feature.dart\n  1:35 avoid_non_null_assertion: '),
          ),
        ),
      );
    },
  );
}
