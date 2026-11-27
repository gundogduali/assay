/// The gate at turn end, end to end through the agent plugin: sessions of
/// Claude Code played against a project through the three hooks that the
/// plugin's hooks file wires, with nothing faked. Each hook is the command
/// the hooks file holds, run by `sh` with a sample of its hook input on
/// standard input: it runs the plugin's POSIX launcher, which runs the
/// plugin's program, built once per test file into the plugin's data
/// directory. The program assay is the real one, activated from its path
/// into a throwaway pub cache, and found by the plugin as a person has it:
/// on PATH, in the pub cache, or by the plugin's setting `assay_command`.
/// The gate judges with both engines for real: assay's own, and the
/// standard analysis command with assay's plugin loaded by the analysis
/// server.
///
/// The project reaches assay as a user's project does: `assay_lints` is
/// its one development dependency, and the preset brings the plugin. Each
/// test plays its sessions in a new project: in no repository, where the
/// changed files are those of the session ledger, or in a throwaway
/// repository, where they are what differs from the mark of the session.
///
/// The tests are in three files, which can run side by side: the sessions
/// that are played alike in no repository and in a throwaway repository,
/// in `hook_sessions_no_repository_test.dart` and
/// `hook_sessions_repository_test.dart`, the latter with the one session
/// that only a repository shows; and in `hook_sessions_test.dart` the
/// project and the wiring themselves, the sessions that are the same
/// wherever the changed files come from, and the project judgement. Each
/// file activates the program, builds the plugin's program and keeps the
/// state of its analysis servers apart, so that no file waits for
/// another. Each prints the time of every turn-end hook it ran, and at
/// the end the range of them. They are slow, and need the network: the
/// activation and the analysis server fetch the packages the program and
/// the plugin depend on.
library;

import 'package:test/test.dart';

import 'activated_assay.dart';
import 'files.dart';
import 'played_session.dart';
import 'plugin_runs.dart';
import 'turn_end_answers.dart';

/// A Dart file with one violation of the blocking rule
/// `avoid_non_null_assertion`, at 1:35.
const assertion = 'int lengthOf(String? text) => text!.length;\n';

/// The same function without the violation.
const assertionFixed = 'int lengthOf(String? text) => text?.length ?? 0;\n';

/// A Dart file that does not compile: a statement without its semicolon.
const doesNotCompile = 'int broken() {\n  return 1\n}\n';

/// A Dart file whose future nobody awaits, at 4:3: a violation of
/// `unawaited_futures`, one of the SDK lints that the recommended preset
/// raises to a warning, which makes it blocking.
const unawaitedSave =
    'Future<void> save() async {}\n'
    '\n'
    'Future<void> run() async {\n'
    '  save();\n'
    '}\n';

/// A Dart file with a number that has no name, at 1:65: a violation of the
/// advisory rule `no_magic_number`.
const magicNumber =
    'Duration timeoutFor(int attempt) => Duration(seconds: attempt * 30);\n';

/// What a suppression of the violation in [assertion] is, on the line above
/// it.
const assertionSuppression = '// ignore: assay/avoid_non_null_assertion\n';

/// What the heading of the part of the new suppressions says after its
/// count: they block the turn end of an agent session.
const suppressionsBlock =
    'they block the turn end, justified or not. Fix what each one hides '
    'and delete it; do not add suppressions to pass the gate. If the '
    'person asked for a suppression, tell the person so and leave it';

/// A Dart file whose one line a comment takes out of the line coverage, at
/// 1:49.
const coverageIgnored =
    'int thrice(int value) => value + value + value; // coverage:ignore-line\n';

/// What the heading of the part of the new coverage-ignore comments says
/// after its count: they block the turn end of an agent session.
const coverageIgnoresBlock =
    'they block the turn end. Cover the code each one hides with a test and '
    'delete it; do not add coverage-ignore comments to pass a coverage '
    'condition. If the person asked for one, tell the person so and leave it';

/// What a line of a message says of a violation that the baseline knows,
/// in a changed file.
const knownButBlocking =
    '[in the baseline; blocks because its file was changed]';

/// The path of the full report of the gate at turn end in [session],
/// relative to the project root.
String reportOf(String session) =>
    '.dart_tool/assay_agent/reports/gate-changed-s-$session.txt';

/// The first line of a message of the gate at turn end with [verdict] and
/// [counts].
String gateHead(String verdict, String counts) =>
    'assay gate: $verdict - scope: changed files - $counts\n';

/// The notice that the gate still fails in the state the agent was last
/// blocked in, with [counts], for the session [session].
String stillFailing(String counts, {required String session}) =>
    'assay gate: STILL FAILING - $counts\n'
    'The agent stopped without changing anything since it was last told '
    'what fails, and was not held again.\n'
    'Full report: ${reportOf(session)}';

/// [text] with every run of spaces and line breaks as one space: a full
/// report without the breaks of its lines.
String inOneLine(String text) => text.replaceAll(RegExp(r'\s+'), ' ');

/// The pubspec of the hooked project: `assay_lints` of this workspace, by
/// path, is its one development dependency.
String hookedPubspec() =>
    'name: hooked_project\n'
    'description: A project for the three hooks of the agent plugin.\n'
    '\n'
    'environment:\n'
    '  sdk: ^3.11.0\n'
    '\n'
    'dev_dependencies:\n'
    '  assay_lints:\n'
    "    path: ${pathIn(workspaceRoot(), 'packages/assay_lints')}\n";

/// The options file of the hooked project: the development variant of the
/// recommended preset, which loads assay's plugin by path, and nothing set
/// of its own.
String hookedOptions() =>
    'include: '
    "${pathIn(workspaceRoot(), 'development_variants/recommended.yaml')}\n";

/// Writes the hooked project into [root]: a package that adopts the
/// recommended preset and reaches assay as a user's project does, which is
/// clean apart from two blocking violations in a file that no session
/// changes, one of a rule of assay and one of an SDK lint. It can be
/// published, so that its files in `lib/` are its API and the cross-file
/// checks find nothing in it.
void writeHookedProject(String root) {
  writeFile(root, 'pubspec.yaml', hookedPubspec());
  writeFile(root, optionsFile, hookedOptions());
  writeFile(root, 'lib/clean.dart', 'int twice(int value) => value + value;\n');
  writeFile(
    root,
    'lib/legacy.dart',
    'int lengthOf(String? text) => text!.length;\n'
        '\n'
        'Future<void> save() async {}\n'
        '\n'
        'Future<void> saveAll() async {\n'
        '  save();\n'
        '}\n',
  );
}

/// A new hooked project of [runs], in a throwaway repository when
/// [inRepository].
Future<HookedProject> setUpHookedProject(
  PluginRuns runs, {
  bool inRepository = false,
}) => runs.setUpProject(
  'hooked_project',
  writeHookedProject,
  inRepository: inRepository,
);

/// Declares the tests that [tests] declares in the group of the sessions
/// played in a project in a throwaway repository when [inRepository], and
/// else in a project in no repository.
///
/// The sessions are not played on Windows: there the hooks run the
/// PowerShell launcher, which these tests do not start.
void sessionsGroup({
  required bool inRepository,
  required void Function() tests,
}) {
  final where = inRepository ? 'in a throwaway repository' : 'in no repository';
  group(
    'a session of Claude Code, played through the three hooks of the agent '
    'plugin as its hooks file wires them, with the real program and both '
    'engines, in a project $where:',
    tests,
    testOn: posixShell,
  );
}

/// The platforms on which the tests that run the hooks run: those whose
/// hooks run the POSIX launcher.
const posixShell = '!windows';

/// Declares the sessions that are played alike in no repository and, with
/// [inRepository], in a throwaway repository, each in a project of [runs].
void sessionsAlike(PluginRuns runs, {required bool inRepository}) {
  _blockAndFix(runs, inRepository: inRepository);
  _sameState(runs, inRepository: inRepository);
  _suppressions(runs, inRepository: inRepository);
  _coverageIgnores(runs, inRepository: inRepository);
  _configurationChanges(runs, inRepository: inRepository);
  _baseline(runs, inRepository: inRepository);
  _seenLate(runs, inRepository: inRepository);
}

void _blockAndFix(PluginRuns runs, {required bool inRepository}) {
  test('an edit adds a blocking violation, and the turn-end hook blocks '
      'the agent with a reason that names the file, the rule and how '
      'to fix it, and nothing of the file with blocking violations '
      'that the session did not change; an edit fixes it, and the hook '
      'lets the agent stop without a word. The hooks are started in a '
      'directory below the project root, as for an agent that works '
      'there', () async {
    final project = await setUpHookedProject(runs, inRepository: inRepository);
    final session = project.session('main-run', workingIn: 'lib');

    await session.start();
    await session.write('lib/feature.dart', assertion);
    final blocked = await session.turnEnd();
    await session.edit(
      'lib/feature.dart',
      replace: 'text!.length',
      by: 'text?.length ?? 0',
    );
    final released = await session.turnEnd(alreadyContinuing: true);

    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(
            gateHead('FAIL', '1 blocking, 0 advisory, 1 changed file'),
          ),
          matches(
            RegExp(
              r'\n\nBlocking violations \(1\)\n'
              r'lib/feature\.dart\n'
              r'  1:35 avoid_non_null_assertion: .+\n'
              r'    fix: .+\n',
            ),
          ),
          isNot(contains('lib/legacy.dart')),
          endsWith('\n\nFull report: ${reportOf('main-run')}'),
        ),
      ),
    );
    expect(
      inOneLine(blocked.fullReport),
      allOf(
        matches(
          RegExp(
            r'^\+- assay gate -+\+ \| Preset recommended \(development '
            r'variant\) \| \| Rules \d+ \| \| Files 1 changed \| ',
          ),
        ),
        contains('| x 1:35 avoid_non_null_assertion blocking |'),
        matches(
          inRepository
              ? RegExp(
                  r'Changed files: from git, compared with the commit \w+ '
                  r'of the mark at `\.dart_tool/assay_agent/marks/'
                  r's-main-run\.[^`]+`',
                )
              : RegExp(
                  'Changed files: from the list of changes at `[^`]+`, '
                  r'since the mark at `\.dart_tool/assay_agent/marks/'
                  r's-main-run\.[^`]+`, as the project is in no git '
                  r'repository\.',
                ),
        ),
        contains("Timings: assay's engine "),
      ),
    );
    expect(project.read('lib/feature.dart'), assertionFixed);
    expect(released, letsTheAgentStopWithoutAWord);
  });
}

void _sameState(PluginRuns runs, {required bool inRepository}) {
  test('a gate that fails blocks the agent once in a state: when the '
      'turn ends again and nothing has changed, the agent is let go '
      'and the person is shown that the gate still fails, at every '
      'such turn end; a change that still fails blocks again, and the '
      'fix lets the agent stop without a word', () async {
    final project = await setUpHookedProject(runs, inRepository: inRepository);
    final session = project.session('same-state');
    const counts = '1 blocking, 0 advisory, 1 changed file';

    await session.start();
    await session.write('lib/feature.dart', assertion);
    final blocked = await session.turnEnd();
    final unchanged = await session.turnEnd(alreadyContinuing: true);
    final unchangedInALaterTurn = await session.turnEnd();
    await session.edit('lib/feature.dart', replace: 'lengthOf', by: 'extentOf');
    final changedAndStillFailing = await session.turnEnd();
    await session.write('lib/feature.dart', assertionFixed);
    final fixed = await session.turnEnd(alreadyContinuing: true);

    final blocks = blocksWith(
      allOf(
        startsWith(gateHead('FAIL', counts)),
        contains('lib/feature.dart\n  1:35 avoid_non_null_assertion: '),
      ),
    );
    final stillFails = letsTheAgentStopAndShowsThePerson(
      stillFailing(counts, session: 'same-state'),
    );
    expect(blocked, blocks);
    expect(unchanged, stillFails);
    expect(unchangedInALaterTurn, stillFails);
    expect(changedAndStillFailing, blocks);
    expect(fixed, letsTheAgentStopWithoutAWord);
  });
}

void _suppressions(PluginRuns runs, {required bool inRepository}) {
  test('a new suppression blocks the turn end, with a justification where '
      'the gate passes, and one without where the gate fails, also once '
      'its file suppresses the rule that asks for the justification', () async {
    final project = await setUpHookedProject(runs, inRepository: inRepository);
    final session = project.session('suppressions');

    await session.start();
    await session.write(
      'lib/justified.dart',
      '// The caller has checked the text.\n$assertionSuppression$assertion',
    );
    final justified = await session.turnEnd();
    await session.write(
      'lib/unjustified.dart',
      '$assertionSuppression$assertion',
    );
    final unjustified = await session.turnEnd();
    await session.edit(
      'lib/unjustified.dart',
      replace: assertionSuppression,
      by:
          '// The suppressions of this file say why elsewhere.\n'
          '// ignore_for_file: assay/suppression_requires_justification\n'
          '\n'
          '$assertionSuppression',
    );
    final ruleSuppressed = await session.turnEnd(alreadyContinuing: true);

    expect(
      justified,
      blocksWith(
        allOf(
          startsWith(
            gateHead(
              'PASS - blocked: new suppressions (1)',
              '0 blocking, 0 advisory, 1 new suppression, 1 changed file',
            ),
          ),
          contains(
            'New suppressions (1) - $suppressionsBlock\n'
            'lib/justified.dart\n'
            '  2 ignore: assay/avoid_non_null_assertion - justified\n',
          ),
        ),
      ),
    );
    expect(
      unjustified,
      blocksWith(
        allOf(
          startsWith(
            gateHead(
              'FAIL - blocked: new suppressions (2)',
              '1 blocking, 0 advisory, 2 new suppressions, 2 changed '
                  'files',
            ),
          ),
          contains(
            'Blocking violations (1)\n'
            'lib/unjustified.dart\n'
            '  1:1 suppression_requires_justification: ',
          ),
          contains(
            'New suppressions (2) - $suppressionsBlock\n'
            'lib/justified.dart\n'
            '  2 ignore: assay/avoid_non_null_assertion - justified\n'
            'lib/unjustified.dart\n'
            '  1 ignore: assay/avoid_non_null_assertion - no '
            'justification\n',
          ),
        ),
      ),
    );
    expect(
      ruleSuppressed,
      blocksWith(
        allOf(
          startsWith(
            gateHead(
              'FAIL - blocked: new suppressions (3)',
              '1 blocking, 0 advisory, 3 new suppressions, 2 changed '
                  'files',
            ),
          ),
          contains(
            'Blocking violations (1)\n'
            'lib/unjustified.dart\n'
            '  4:1 suppression_requires_justification: ',
          ),
          contains(
            'lib/unjustified.dart\n'
            '  2 ignore_for_file: assay/suppression_requires_justification'
            ' - justified\n'
            '  4 ignore: assay/avoid_non_null_assertion - no '
            'justification\n',
          ),
        ),
      ),
    );
  });
}

void _coverageIgnores(PluginRuns runs, {required bool inRepository}) {
  test('a new coverage-ignore comment blocks the turn end, although the '
      'gate passes and judges no coverage at turn end; the next turn end in '
      'the same state lets the agent stop and shows the person that the '
      'gate still fails, and deleting the comment lets the agent stop '
      'without a word', () async {
    final project = await setUpHookedProject(runs, inRepository: inRepository);
    final session = project.session('coverage-ignores');
    const counts =
        '0 blocking, 0 advisory, 1 new coverage-ignore comment, 1 changed '
        'file';

    await session.start();
    await session.write('lib/feature.dart', coverageIgnored);
    final blocked = await session.turnEnd();
    final unchanged = await session.turnEnd(alreadyContinuing: true);
    await session.edit(
      'lib/feature.dart',
      replace: ' // coverage:ignore-line',
      by: '',
    );
    final deleted = await session.turnEnd();

    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(
            gateHead(
              'PASS - blocked: new coverage-ignore comments (1)',
              counts,
            ),
          ),
          contains(
            'Next: cover what each new coverage-ignore comment hides and '
            'delete the comment. ',
          ),
          contains(
            'New coverage-ignore comments (1) - $coverageIgnoresBlock\n'
            'lib/feature.dart\n'
            '  1 coverage:ignore-line\n',
          ),
        ),
      ),
    );
    expect(
      unchanged,
      letsTheAgentStopAndShowsThePerson(
        stillFailing(counts, session: 'coverage-ignores'),
      ),
    );
    expect(project.read('lib/feature.dart'), isNot(contains('coverage:')));
    expect(deleted, letsTheAgentStopWithoutAWord);
  });
}

void _configurationChanges(PluginRuns runs, {required bool inRepository}) {
  test('a configuration change is listed and fails nothing, also where '
      'it silences what blocked: a rule switched off under `assay:`, a '
      'severity lowered under `analyzer: errors:` and an SDK lint '
      'switched off under `linter: rules:` are each told once, and '
      'the turn end after the last one says nothing', () async {
    final project = await setUpHookedProject(runs, inRepository: inRepository);
    final session = project.session('configuration');
    final options = project.read(optionsFile);

    await session.start();
    await session.write('lib/feature.dart', '$assertion\n$unawaitedSave');
    final blocked = await session.turnEnd();
    await session.write(
      optionsFile,
      '$options\nassay:\n  rules:\n    avoid_non_null_assertion: false\n',
    );
    final ruleOff = await session.turnEnd(alreadyContinuing: true);
    await session.edit(
      optionsFile,
      replace: '\nassay:\n',
      by:
          '\nanalyzer:\n  errors:\n    unawaited_futures: info\n'
          '\nassay:\n',
    );
    final severityLowered = await session.turnEnd(alreadyContinuing: true);
    await session.edit(
      optionsFile,
      replace: '\nassay:\n',
      by:
          '\nlinter:\n  rules:\n    unawaited_futures: false\n'
          '\nassay:\n',
    );
    final lintOff = await session.turnEnd();
    final nothingNew = await session.turnEnd();

    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(
            gateHead('FAIL', '2 blocking, 0 advisory, 1 changed file'),
          ),
          contains('  1:35 avoid_non_null_assertion: '),
          contains('  6:3 unawaited_futures [sdk]: '),
          isNot(contains('Configuration changes')),
        ),
      ),
    );
    expect(
      ruleOff,
      blocksWith(
        allOf(
          startsWith(
            gateHead(
              'FAIL',
              '1 blocking, 0 advisory, 1 configuration change, 1 '
                  'changed file',
            ),
          ),
          isNot(contains('avoid_non_null_assertion: The ')),
          contains('  6:3 unawaited_futures [sdk]: '),
          contains(
            'Configuration changes (1)\n'
            '  assay.rules.avoid_non_null_assertion.enabled: true -> '
            'false\n',
          ),
        ),
      ),
    );
    expect(
      severityLowered,
      handsOver(
        allOf(
          startsWith(
            gateHead(
              'PASS',
              '0 blocking, 1 advisory, 2 configuration changes, 1 '
                  'changed file',
            ),
          ),
          contains(
            'Configuration changes (1 new)\n'
            '  analyzer.errors.unawaited_futures: "warning" -> "info"\n',
          ),
          contains(
            'Advisory violations in changed files (1 new) - they do not '
            'fail the gate\n'
            'lib/feature.dart\n'
            '  6:3 unawaited_futures [sdk]: ',
          ),
        ),
      ),
    );
    expect(
      lintOff,
      handsOver(
        allOf(
          startsWith(
            gateHead(
              'PASS',
              '0 blocking, 0 advisory, 3 configuration changes, 1 '
                  'changed file',
            ),
          ),
          contains(
            'Configuration changes (1 new)\n'
            '  linter.rules.unawaited_futures: true -> false\n',
          ),
        ),
      ),
    );
    expect(nothingNew, letsTheAgentStopWithoutAWord);
  });
}

void _baseline(PluginRuns runs, {required bool inRepository}) {
  test('the baseline lets nothing pass at turn end: entries that the '
      'session adds to it block, although no file changed, and '
      'removing them lets the agent stop; and a violation that the '
      'baseline knows blocks once its file is changed, on a line that '
      'says so', () async {
    final project = await setUpHookedProject(runs, inRepository: inRepository);
    // A person adopts assay in a project with standing violations.
    final adopting = await project.assay(['baseline', 'update', '--add']);
    final adopted = project.read(baselineFile);
    // A violation that came after the baseline, and before the session.
    project
      ..write('lib/later.dart', assertion)
      ..checkIn();
    final session = project.session('baseline');

    await session.start();
    final before = await session.turnEnd();
    // A shell command of the agent, which no hook sees.
    final growing = await project.assay(['baseline', 'update', '--add']);
    final grownTo = entriesIn(project.read(baselineFile));
    final grown = await session.turnEnd();
    project.write(baselineFile, adopted);
    final removed = await session.turnEnd(alreadyContinuing: true);
    await session.edit('lib/legacy.dart', replace: 'saveAll', by: 'saveBoth');
    final known = await session.turnEnd();

    expect(adopting.exitCode, 0, reason: adopting.err);
    expect(entriesIn(adopted), 2);
    expect(before, letsTheAgentStopWithoutAWord);
    expect(growing.exitCode, 0, reason: growing.err);
    expect(grownTo, 3);
    expect(
      grown,
      blocksWith(
        allOf(
          startsWith(
            gateHead(
              'FAIL',
              '0 blocking, 0 advisory, 1 baseline entry added, 0 '
                  'changed files',
            ),
          ),
          contains('Baseline growth (1) - '),
          matches(
            RegExp(
              r'\ngrowth record 2 of \S+, 1 entry added\n'
              r'  lib/later\.dart: avoid_non_null_assertion\n',
            ),
          ),
        ),
      ),
    );
    expect(removed, letsTheAgentStopWithoutAWord);
    expect(
      known,
      blocksWith(
        allOf(
          startsWith(
            gateHead('FAIL', '2 blocking, 0 advisory, 1 changed file'),
          ),
          contains(
            'lib/legacy.dart\n'
            '  1:35 avoid_non_null_assertion $knownButBlocking: ',
          ),
          contains('  6:3 unawaited_futures [sdk] $knownButBlocking: '),
        ),
      ),
    );
  });
}

void _seenLate(PluginRuns runs, {required bool inRepository}) {
  test('a session whose first hook is not the one at session start is '
      'judged all the same, and the person is told once that it was '
      'first seen late, in the answer that blocks the agent', () async {
    final project = await setUpHookedProject(runs, inRepository: inRepository);
    final session = project.session('seen-late');

    await session.write('lib/feature.dart', assertion);
    // A hook after an edit that failed did not see the session first, and
    // logged why: the test shows it where it fails, as the project is gone
    // once the test is over.
    final failures = project.hookFailures();
    final blocked = await session.turnEnd();
    await session.write('lib/feature.dart', assertionFixed);
    final released = await session.turnEnd(alreadyContinuing: true);

    expect(failures, isEmpty, reason: 'The hook after an edit failed.');
    expect(
      blocked,
      blocksWith(
        allOf(
          startsWith(
            gateHead('FAIL', '1 blocking, 0 advisory, 1 changed file'),
          ),
          contains('lib/feature.dart\n  1:35 avoid_non_null_assertion: '),
        ),
        toPerson: matches(
          RegExp(
            '^assay gate: this session was first seen at '
            r'\d{4}-\d\d-\d\d \d\d:\d\d:\d\d UTC, by the hook after an '
            'edit, so commits made earlier in this session were not '
            r'judged\.\n'
            'To avoid this, enable the agent plugin and install assay '
            'before a session starts, and do not remove '
            r'`\.dart_tool/assay_agent` during a session; a hook at session '
            r'start that failed says why in `\.dart_tool/assay_agent/'
            r'hooks\.log`\.$',
          ),
        ),
      ),
    );
    expect(released, letsTheAgentStopWithoutAWord);
  });
}
