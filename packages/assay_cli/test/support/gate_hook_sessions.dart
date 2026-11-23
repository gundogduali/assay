/// The gate at turn end, end to end: sessions of Claude Code played against
/// a fixture project through the three hooks that `assay init --agent
/// claude-code` wires, with nothing faked. Each hook is the command line
/// the settings of the project hold, run through a shell with a sample of
/// its hook input on standard input: it goes to the project directory and
/// starts the bare command `assay`, which the shell finds on the PATH. The
/// program is the real one, activated from its path into a throwaway pub
/// cache, and the gate judges with both engines for real: assay's own, and
/// the standard analysis command with assay's plugin loaded by the
/// analysis server.
///
/// The fixture reaches assay as a user's project does: `assay_lints` is its
/// one development dependency, and the preset brings the plugin. Each test
/// plays its sessions in a copy of the fixture in a temporary directory:
/// in no repository, where the changed files are those of the session
/// ledger, or in a throwaway repository, where they are what differs from
/// the session base.
///
/// A program that was activated from a path is started through the Dart
/// tool, which writes lines of its own on standard output before the
/// program writes its answer. The tests read the answer after those lines.
///
/// The tests are in three files, which run side by side: the sessions that
/// are played alike in no repository and in a throwaway repository, in
/// `gate_hooks_no_repository_test.dart` and
/// `gate_hooks_repository_test.dart`, the latter with the one session that
/// only a repository shows; and in `gate_hooks_test.dart` the fixture
/// itself, the sessions that are the same wherever the changed files come
/// from, and the project judgement. Each file activates the program and
/// keeps the state of its analysis servers apart, so that no file waits
/// for another. Each prints the time of every turn-end hook it ran, and at
/// the end the range of them. They are slow, and need the network: the
/// activation and the analysis server fetch the packages the program and
/// the plugin depend on.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import 'activated_program.dart';
import 'gate_runs.dart';
import 'played_session.dart';

/// The fixture project the sessions are played in.
const hookedFixture = 'hooked_project';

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

/// What a line of a message says of a violation that the baseline knows,
/// in a changed file.
const knownButBlocking =
    '[in the baseline; blocks because its file was changed]';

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
    'Full report: .dart_tool/assay/reports/gate-changed-s-$session.txt';

/// [text] with every run of spaces and line breaks as one space: a full
/// report without the breaks of its lines.
String inOneLine(String text) => text.replaceAll(RegExp(r'\s+'), ' ');

/// The program and the analysis servers of the tests of one file: the
/// program activated once into a throwaway pub cache, and one state
/// directory for every analysis server that a gate of those tests starts.
final class GateHookRuns {
  /// Creates the runs of the tests declared after it, in copies of the
  /// fixture project named [fixture]. It is created where the tests of a
  /// file are declared, in `main`: it activates the program before the
  /// first of those tests, and deletes what it made when they are over.
  GateHookRuns({this.fixture = hookedFixture}) {
    setUpAll(() async {
      _program = await activateProgram();
      final state = Directory.systemTemp.createTempSync('assay_state_');
      addTearDown(() => state.deleteSync(recursive: true));
      _analyzerState = state.resolveSymbolicLinksSync();
    });
    tearDownAll(_printTimes);
  }

  /// The fixture project the tests set up copies of.
  final String fixture;

  ActivatedProgram? _program;

  String? _analyzerState;

  /// How long each turn-end hook of the tests took.
  final _times = <Duration>[];

  /// The program the hooks start.
  ActivatedProgram get program =>
      _program ?? fail('The program is activated before the first test.');

  /// The state directory of every analysis server that the tests start.
  String get analyzerState =>
      _analyzerState ??
      fail('The state directory is made before the first test.');

  /// A copy of the fixture with the three hooks wired, for one test.
  Future<HookedProject> setUpProject({bool inRepository = false}) async {
    final project = await HookedProject.setUp(
      program: program,
      fixture: fixture,
      analyzerState: analyzerState,
      inRepository: inRepository,
    );
    addTearDown(() => _times.addAll(project.turnEndTimes));
    return project;
  }

  void _printTimes() {
    if (_times.isEmpty) return;
    String seconds(Duration time) =>
        '${(time.inMilliseconds / 1000).toStringAsFixed(1)} s';
    final sorted = [..._times]..sort();
    // The test run shows this line: the times are what it is for.
    // ignore: avoid_print
    print(
      'turn-end hooks on Dart ${Platform.version.split(' ').first}: '
      '${sorted.length} calls, from ${seconds(sorted.first)} to '
      '${seconds(sorted.last)}, half of them within '
      '${seconds(sorted[sorted.length ~/ 2])}. The longest is the call in '
      'which the analysis server compiles the plugin.',
    );
  }
}

/// Declares the tests that [tests] declares in the group of the sessions
/// played in a project in a throwaway repository when [inRepository], and
/// else in a project in no repository.
///
/// The sessions are not played on Windows. The hooks that `assay init`
/// wires are command lines of a POSIX shell, `cd "$CLAUDE_PROJECT_DIR" &&
/// assay …`, which the shell of Windows does not read so; which shell
/// Claude Code runs a hook in there, and so which command line a hook needs
/// there, is not known yet.
void sessionsGroup({
  required bool inRepository,
  required void Function() tests,
}) {
  final where = inRepository ? 'in a throwaway repository' : 'in no repository';
  group(
    'a session of Claude Code, played through the three hooks as the '
    'settings wire them, with the real program and both engines, in a '
    'project $where:',
    tests,
    testOn: posixShell,
  );
}

/// The platforms on which the tests that run the hooks run: those whose
/// shell reads the command line of a hook, which is POSIX shell.
const posixShell = '!windows';

/// Declares the sessions that are played alike in no repository and, with
/// [inRepository], in a throwaway repository, each in a project of [runs].
void sessionsAlike(GateHookRuns runs, {required bool inRepository}) {
  test('an edit adds a blocking violation, and the turn-end hook blocks '
      'the agent with a reason that names the file, the rule and how '
      'to fix it, and nothing of the file with blocking violations '
      'that the session did not change; an edit fixes it, and the hook '
      'lets the agent stop without a word. The hooks are started in a '
      'directory below the project root, as for an agent that works '
      'there', () async {
    final project = await runs.setUpProject(inRepository: inRepository);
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
          endsWith(
            '\n\nFull report: '
            '.dart_tool/assay/reports/gate-changed-s-main-run.txt',
          ),
        ),
      ),
    );
    expect(
      inOneLine(blocked.fullReport),
      allOf(
        matches(
          RegExp(
            r'^assay gate \* recommended \(development variant\) \* '
            r'\d+ rules \* 1 changed file ',
          ),
        ),
        contains('x 1:35 avoid_non_null_assertion'),
        contains(
          inRepository
              ? 'Changed files: from git, compared with the session base '
              : 'Changed files: from the session ledger of the session '
                    '`main-run`, as the project is in no git repository.',
        ),
        contains("Timings: assay's engine "),
      ),
    );
    expect(project.read('lib/feature.dart'), assertionFixed);
    expect(released, letsTheAgentStopWithoutAWord);
  });

  test('a gate that fails blocks the agent once in a state: when the '
      'turn ends again and nothing has changed, the agent is let go '
      'and the person is shown that the gate still fails, at every '
      'such turn end; a change that still fails blocks again, and the '
      'fix lets the agent stop without a word', () async {
    final project = await runs.setUpProject(inRepository: inRepository);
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

  test('a new suppression with a justification is listed and does not '
      'block; one without blocks, also once its file suppresses the '
      'rule that asks for the justification', () async {
    final project = await runs.setUpProject(inRepository: inRepository);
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
      handsOver(
        allOf(
          startsWith(
            gateHead(
              'PASS',
              '0 blocking, 0 advisory, 1 new suppression, 1 changed file',
            ),
          ),
          contains(
            'New suppressions (1 new)\n'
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
              'FAIL',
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
            'New suppressions (2)\n'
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
              'FAIL',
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

  test('a configuration change is listed and fails nothing, also where '
      'it silences what blocked: a rule switched off under `assay:`, a '
      'severity lowered under `analyzer: errors:` and an SDK lint '
      'switched off under `linter: rules:` are each told once, and '
      'the turn end after the last one says nothing', () async {
    final project = await runs.setUpProject(inRepository: inRepository);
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

  test('the baseline lets nothing pass at turn end: entries that the '
      'session adds to it block, although no file changed, and '
      'removing them lets the agent stop; and a violation that the '
      'baseline knows blocks once its file is changed, on a line that '
      'says so', () async {
    final project = await runs.setUpProject(inRepository: inRepository);
    // A person adopts assay in a project with standing violations.
    final adopting = await project.assay(['baseline', 'update', '--add']);
    final adopted = project.read(Baseline.fileName);
    final entriesAdopted = Baseline.parse(adopted).entries.length;
    // A violation that came after the baseline, and before the session.
    project
      ..write('lib/later.dart', assertion)
      ..checkIn();
    final session = project.session('baseline');

    await session.start();
    final before = await session.turnEnd();
    // A shell command of the agent, which no hook sees.
    final growing = await project.assay(['baseline', 'update', '--add']);
    final entriesGrown = Baseline.parse(
      project.read(Baseline.fileName),
    ).entries.length;
    final grown = await session.turnEnd();
    project.write(Baseline.fileName, adopted);
    final removed = await session.turnEnd(alreadyContinuing: true);
    await session.edit('lib/legacy.dart', replace: 'saveAll', by: 'saveBoth');
    final known = await session.turnEnd();

    expect(adopting.exitCode, 0, reason: adopting.err);
    expect(entriesAdopted, 2);
    expect(before, letsTheAgentStopWithoutAWord);
    expect(growing.exitCode, 0, reason: growing.err);
    expect(entriesGrown, 3);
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

  test('a session whose first hook is not the one at session start is '
      'judged all the same, and the person is told once that it was '
      'first seen late, in the answer that blocks the agent', () async {
    final project = await runs.setUpProject(inRepository: inRepository);
    final session = project.session('seen-late');

    await session.write('lib/feature.dart', assertion);
    final blocked = await session.turnEnd();
    await session.write('lib/feature.dart', assertionFixed);
    final released = await session.turnEnd(alreadyContinuing: true);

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
            r'To avoid this, wire the session-start hook \(`assay '
            r'session start`\) and do not remove `\.dart_tool/assay` '
            r'during a session\.$',
          ),
        ),
      ),
    );
    expect(released, letsTheAgentStopWithoutAWord);
  });
}
