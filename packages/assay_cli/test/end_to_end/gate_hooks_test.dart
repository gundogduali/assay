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
/// The tests print the time of every turn-end hook, and at the end the
/// range of them. They are slow, and need the network: the activation and
/// the analysis server fetch the packages the program and the plugin
/// depend on.
@Tags(['slow', 'end_to_end'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import '../support/activated_program.dart';
import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/played_session.dart';

const _fixture = 'hooked_project';

/// A Dart file whose future nobody awaits, at 4:3: a violation of
/// `unawaited_futures`, one of the SDK lints that the recommended preset
/// raises to a warning, which makes it blocking.
const _unawaited =
    'Future<void> save() async {}\n'
    '\n'
    'Future<void> run() async {\n'
    '  save();\n'
    '}\n';

/// A Dart file with a number that has no name, at 1:65: a violation of the
/// advisory rule `no_magic_number`.
const _magicNumber =
    'Duration timeoutFor(int attempt) => Duration(seconds: attempt * 30);\n';

/// What a suppression of the violation in [assertion] is, on the line above
/// it.
const _suppression = '// ignore: assay/avoid_non_null_assertion\n';

/// What a line of a message says of a violation that the baseline knows,
/// in a changed file.
const _knownButBlocking =
    '[in the baseline; blocks because its file was changed]';

/// The first line of a message of the gate at turn end with [verdict] and
/// [counts].
String _head(String verdict, String counts) =>
    'assay gate: $verdict - scope: changed files - $counts\n';

/// The notice that the gate still fails in the state the agent was last
/// blocked in, with [counts], for the session [session].
String _stillFailing(String counts, {required String session}) =>
    'assay gate: STILL FAILING - $counts\n'
    'The agent stopped without changing anything since it was last told '
    'what fails, and was not held again.\n'
    'Full report: .dart_tool/assay/reports/gate-changed-s-$session.txt';

/// [text] with every run of spaces and line breaks as one space: a full
/// report without the breaks of its lines.
String _inOneLine(String text) => text.replaceAll(RegExp(r'\s+'), ' ');

/// What [run], a run of `gate --reporter json`, says of each violation:
/// what the baseline holds of it, its rule and its file.
List<String> _baselineOfEach(ActivatedRun run) => [
  if (jsonDecode(run.out) case {'violations': final List<Object?> violations})
    for (final violation in violations)
      if (violation case {
        'rule': final String rule,
        'file': final String file,
        'baseline': final Object? baseline,
      })
        '$baseline $rule $file',
];

void main() {
  late ActivatedProgram program;

  /// The state directory of the analysis servers that the gate starts.
  late String analyzerState;

  /// How long each turn-end hook of the run took.
  final times = <Duration>[];

  setUpAll(() async {
    program = await activateProgram();
    final state = Directory.systemTemp.createTempSync('assay_state_');
    addTearDown(() => state.deleteSync(recursive: true));
    analyzerState = state.resolveSymbolicLinksSync();
  });

  tearDownAll(() {
    if (times.isEmpty) return;
    String seconds(Duration time) =>
        '${(time.inMilliseconds / 1000).toStringAsFixed(1)} s';
    final sorted = [...times]..sort();
    // The test run shows this line: the times are what it is for.
    // ignore: avoid_print
    print(
      'turn-end hooks on Dart ${Platform.version.split(' ').first}: '
      '${sorted.length} calls, from ${seconds(sorted.first)} to '
      '${seconds(sorted.last)}, half of them within '
      '${seconds(sorted[sorted.length ~/ 2])}. The longest is the call in '
      'which the analysis server compiles the plugin.',
    );
  });

  /// A copy of the fixture with the three hooks wired, for one test.
  Future<HookedProject> setUpProject({bool inRepository = false}) async {
    final project = await HookedProject.setUp(
      program: program,
      fixture: _fixture,
      analyzerState: analyzerState,
      inRepository: inRepository,
    );
    addTearDown(() => times.addAll(project.turnEndTimes));
    return project;
  }

  group('the fixture project of the hooks', () {
    test('has assay_lints, by path, as its one development dependency, '
        'names neither the rules and the plugin nor the command-line '
        'program, and adopts the development variant of the recommended '
        'preset with nothing set of its own, no severity among it', () {
      final root = fixtureProject(_fixture);
      final pubspec =
          loadYaml(File(p.join(root, 'pubspec.yaml')).readAsStringSync())
              as YamlMap;
      final options = loadYaml(
        File(p.join(root, optionsFile)).readAsStringSync(),
      );

      expect(pubspec['dev_dependencies'], {
        'assay_lints': {'path': '../../../../assay_lints'},
      });
      expect(pubspec.keys, isNot(contains('dependencies')));
      expect(pubspec.keys, isNot(contains('dependency_overrides')));
      expect(options, {
        'include': '../../../../../development_variants/recommended.yaml',
      });
    });

    test('is set up by `assay init --agent claude-code`, run as the bare '
        'command of a throwaway pub cache: it adopts the recommended '
        'preset in the options file and writes into the shared settings '
        'the three hooks that every session of these tests runs, each of '
        'which goes to the project directory and starts the bare command; '
        'the copy that is analysed loads the plugin from its source', () async {
      final project = await setUpProject();

      expect(program.command.existsSync(), isTrue);
      expect(
        p.isWithin(
          Directory.systemTemp.resolveSymbolicLinksSync(),
          program.pubCache,
        ),
        isTrue,
      );
      expect(
        project.initPrinted,
        allOf(
          contains('analysis_options.yaml  [created]'),
          contains('.claude/settings.json  [created]'),
        ),
      );
      expect(
        project.optionsOfInit,
        'include: package:assay_lints/recommended.yaml\n',
      );
      expect(project.hookCommands, {
        ClaudeCodeHook.sessionStart:
            r'cd "$CLAUDE_PROJECT_DIR" && '
            'assay session start --agent claude-code',
        ClaudeCodeHook.afterEdit:
            r'cd "$CLAUDE_PROJECT_DIR" && '
            'assay ledger record --agent claude-code',
        ClaudeCodeHook.turnEnd:
            r'cd "$CLAUDE_PROJECT_DIR" && '
            'assay gate --agent claude-code',
      });
      expect(
        loadYaml(project.read(optionsFile)),
        containsPair(
          'include',
          p.join(workspaceRoot(), 'development_variants', 'recommended.yaml'),
        ),
      );
    });
  });

  for (final inRepository in [false, true]) {
    final where = inRepository
        ? 'in a throwaway repository'
        : 'in no repository';

    group('a session of Claude Code, played through the three hooks as the '
        'settings wire them, with the real program and both engines, in a '
        'project $where:', () {
      test('an edit adds a blocking violation, and the turn-end hook blocks '
          'the agent with a reason that names the file, the rule and how '
          'to fix it, and nothing of the file with blocking violations '
          'that the session did not change; an edit fixes it, and the hook '
          'lets the agent stop without a word. The hooks are started in a '
          'directory below the project root, as for an agent that works '
          'there', () async {
        final project = await setUpProject(inRepository: inRepository);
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
                _head('FAIL', '1 blocking, 0 advisory, 1 changed file'),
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
          _inOneLine(blocked.fullReport),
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
        final project = await setUpProject(inRepository: inRepository);
        final session = project.session('same-state');
        const counts = '1 blocking, 0 advisory, 1 changed file';

        await session.start();
        await session.write('lib/feature.dart', assertion);
        final blocked = await session.turnEnd();
        final unchanged = await session.turnEnd(alreadyContinuing: true);
        final unchangedInALaterTurn = await session.turnEnd();
        await session.edit(
          'lib/feature.dart',
          replace: 'lengthOf',
          by: 'extentOf',
        );
        final changedAndStillFailing = await session.turnEnd();
        await session.write('lib/feature.dart', assertionFixed);
        final fixed = await session.turnEnd(alreadyContinuing: true);

        final blocks = blocksWith(
          allOf(
            startsWith(_head('FAIL', counts)),
            contains('lib/feature.dart\n  1:35 avoid_non_null_assertion: '),
          ),
        );
        final stillFails = letsTheAgentStopAndShowsThePerson(
          _stillFailing(counts, session: 'same-state'),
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
        final project = await setUpProject(inRepository: inRepository);
        final session = project.session('suppressions');

        await session.start();
        await session.write(
          'lib/justified.dart',
          '// The caller has checked the text.\n$_suppression$assertion',
        );
        final justified = await session.turnEnd();
        await session.write('lib/unjustified.dart', '$_suppression$assertion');
        final unjustified = await session.turnEnd();
        await session.edit(
          'lib/unjustified.dart',
          replace: _suppression,
          by:
              '// The suppressions of this file say why elsewhere.\n'
              '// ignore_for_file: assay/suppression_requires_justification\n'
              '\n'
              '$_suppression',
        );
        final ruleSuppressed = await session.turnEnd(alreadyContinuing: true);

        expect(
          justified,
          handsOver(
            allOf(
              startsWith(
                _head(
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
                _head(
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
                _head(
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
        final project = await setUpProject(inRepository: inRepository);
        final session = project.session('configuration');
        final options = project.read(optionsFile);

        await session.start();
        await session.write('lib/feature.dart', '$assertion\n$_unawaited');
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
                _head('FAIL', '2 blocking, 0 advisory, 1 changed file'),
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
                _head(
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
                _head(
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
                _head(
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
        final project = await setUpProject(inRepository: inRepository);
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
        await session.edit(
          'lib/legacy.dart',
          replace: 'saveAll',
          by: 'saveBoth',
        );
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
                _head(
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
                _head('FAIL', '2 blocking, 0 advisory, 1 changed file'),
              ),
              contains(
                'lib/legacy.dart\n'
                '  1:35 avoid_non_null_assertion $_knownButBlocking: ',
              ),
              contains('  6:3 unawaited_futures [sdk] $_knownButBlocking: '),
            ),
          ),
        );
      });

      test('a session whose first hook is not the one at session start is '
          'judged all the same, and the person is told once that it was '
          'first seen late, in the answer that blocks the agent', () async {
        final project = await setUpProject(inRepository: inRepository);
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
                _head('FAIL', '1 blocking, 0 advisory, 1 changed file'),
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

      // Only in a repository does the gate see a change that no hook saw:
      // there the changed files are what differs from the session base.
      if (inRepository) {
        test(
          'every file that differs from the session base is a changed file, '
          'whoever changed it: a file that a person left uncommitted before '
          'the session blocks the agent, and so does a file that the agent '
          'wrote with a shell command and committed, which no hook saw',
          () async {
            final project = await setUpProject(inRepository: true);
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
              ..write('lib/committed.dart', _unawaited);
            repository.commit('A commit of the agent');
            final heldForTheCommit = await session.turnEnd(
              alreadyContinuing: true,
            );
            project.write(
              'lib/committed.dart',
              _unawaited.replaceFirst('  save();', '  await save();'),
            );
            repository.commit('Another commit of the agent');
            final released = await session.turnEnd(alreadyContinuing: true);

            expect(
              heldForTheDraft,
              blocksWith(
                allOf(
                  startsWith(
                    _head('FAIL', '1 blocking, 0 advisory, 2 changed files'),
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
                    _head('FAIL', '1 blocking, 0 advisory, 3 changed files'),
                  ),
                  contains(
                    'lib/committed.dart\n  4:3 unawaited_futures [sdk]: ',
                  ),
                  isNot(contains('lib/draft.dart')),
                ),
              ),
            );
            expect(released, letsTheAgentStopWithoutAWord);
          },
        );
      }

      // What follows is the same wherever the changed files come from, and
      // is played once.
      if (!inRepository) {
        test('a blocking SDK lint blocks as a blocking rule does: one that the '
            'preset raises to a warning, with its how-to-fix line; once the '
            'future is awaited the agent stops without a word', () async {
          final project = await setUpProject();
          final session = project.session('sdk-lint');

          await session.start();
          await session.write('lib/saving.dart', _unawaited);
          final blocked = await session.turnEnd();
          await session.edit(
            'lib/saving.dart',
            replace: '  save();',
            by: '  await save();',
          );
          final released = await session.turnEnd(alreadyContinuing: true);

          expect(
            blocked,
            blocksWith(
              allOf(
                startsWith(
                  _head('FAIL', '1 blocking, 0 advisory, 1 changed file'),
                ),
                matches(
                  RegExp(
                    r'\n\nBlocking violations \(1\)\n'
                    r'lib/saving\.dart\n'
                    r'  4:3 unawaited_futures \[sdk\]: .+\n'
                    r'    fix: .+\n',
                  ),
                ),
              ),
            ),
          );
          expect(released, letsTheAgentStopWithoutAWord);
        });

        test('a changed file that does not compile blocks: its compile error '
            'heads the message, before the blocking violation of another '
            'file, it is listed as not judged, and no violation in it is '
            'reported; once it compiles, its violation is reported', () async {
          final project = await setUpProject();
          final session = project.session('compile-error');

          await session.start();
          await session.write('lib/feature.dart', assertion);
          await session.write('lib/broken.dart', '$doesNotCompile$assertion');
          final notJudged = await session.turnEnd();
          await session.edit(
            'lib/broken.dart',
            replace: 'return 1\n',
            by: 'return 1;\n',
          );
          final judged = await session.turnEnd(alreadyContinuing: true);

          expect(
            notJudged,
            blocksWith(
              allOf(
                startsWith(
                  _head(
                    'FAIL',
                    '1 blocking, 0 advisory, 1 file not judged, 2 changed files',
                  ),
                ),
                matches(
                  RegExp(
                    r'\n\nCompile errors \(1\) - 1 file not judged; rules are '
                    r'applied to a file once it compiles\n'
                    r'lib/broken\.dart\n'
                    r'  2:\d+ \w+: .+\n'
                    r'\n'
                    r'Blocking violations \(1\)\n'
                    r'lib/feature\.dart\n'
                    '  1:35 avoid_non_null_assertion: ',
                  ),
                ),
                isNot(contains('4:35')),
              ),
            ),
          );
          expect(
            _inOneLine(notJudged.fullReport),
            contains('lib/broken.dart [not judged * 1 compile error]'),
          );
          expect(
            judged,
            blocksWith(
              allOf(
                startsWith(
                  _head('FAIL', '2 blocking, 0 advisory, 2 changed files'),
                ),
                isNot(contains('Compile errors')),
                contains('lib/broken.dart\n  4:35 avoid_non_null_assertion: '),
                contains('lib/feature.dart\n  1:35 avoid_non_null_assertion'),
              ),
            ),
          );
        });

        test('an advisory violation does not block: it is handed to the agent '
            'once, on a turn end that passes, and the next turn end in the '
            'same state gives no output', () async {
          final project = await setUpProject();
          final session = project.session('advisory');

          await session.start();
          await session.write('lib/timeouts.dart', _magicNumber);
          final handedOver = await session.turnEnd();
          final sameState = await session.turnEnd();

          expect(
            handedOver,
            handsOver(
              allOf(
                startsWith(
                  _head('PASS', '0 blocking, 1 advisory, 1 changed file'),
                ),
                matches(
                  RegExp(
                    r'\n\nAdvisory violations in changed files \(1 new\) - '
                    r'they do not fail the gate\n'
                    r'lib/timeouts\.dart\n'
                    r'  1:65 no_magic_number: .+\n'
                    r'    fix: .+\n',
                  ),
                ),
              ),
            ),
          );
          expect(sameState, letsTheAgentStopWithoutAWord);
        });

        test('a configuration that the session made invalid blocks, with the '
            'file and the key in the reason; once it is valid again the agent '
            'stops without a word', () async {
          final project = await setUpProject();
          final session = project.session('invalid');
          const wrongParameter =
              '\nassay:\n  rules:\n    avoid_dynamic:\n      max: 3\n';

          await session.start();
          await session.write(
            optionsFile,
            '${project.read(optionsFile)}$wrongParameter',
          );
          final blocked = await session.turnEnd();
          await session.edit(optionsFile, replace: wrongParameter, by: '');
          final released = await session.turnEnd(alreadyContinuing: true);

          expect(
            blocked,
            blocksWith(
              allOf(
                startsWith(
                  _head(
                    'FAIL',
                    '1 configuration error, nothing is judged reliably',
                  ),
                ),
                contains(
                  'Configuration errors (1)\n'
                  'analysis_options.yaml: assay.rules.avoid_dynamic.max\n'
                  '  The rule `avoid_dynamic` has no rule parameter named '
                  '`max`.\n',
                ),
              ),
            ),
          );
          expect(released, letsTheAgentStopWithoutAWord);
        });

        test('a message stays within its budget when the change has more '
            'violations than it holds: the rest is counted, and the full '
            'report at the path of the last line lists every one', () async {
          const violations = 400;
          final project = await setUpProject();
          final session = project.session('budget');

          await session.start();
          await session.write(
            'lib/many.dart',
            [
              for (var index = 0; index < violations; index++)
                'int lengthOf$index(String? text) => text!.length;\n',
            ].join(),
          );
          final blocked = await session.turnEnd();

          expect(
            blocked,
            blocksWith(
              startsWith(
                _head(
                  'FAIL',
                  '$violations blocking, 0 advisory, 1 changed file',
                ),
              ),
            ),
          );
          final message = blocked.message ?? fail('No message: $blocked');
          final listed = RegExp(
            r'^  \d+:\d+ avoid_non_null_assertion',
            multiLine: true,
          ).allMatches(message).length;
          final leftOut = RegExp(
            r'^  \+(\d+) more in the full report$',
            multiLine: true,
          ).firstMatch(message);
          expect(message.length, lessThanOrEqualTo(GateMessage.budget));
          expect(leftOut, isNotNull, reason: message);
          expect(listed + int.parse(leftOut?[1] ?? ''), violations);
          expect(listed, greaterThan(100));
          expect(
            RegExp(
              r'^\s+x \d+:\d+\s+avoid_non_null_assertion$',
              multiLine: true,
            ).allMatches(blocked.fullReport),
            hasLength(violations),
          );
        });

        test('a gate that could not run never holds the agent: with a hook '
            'input that is not the one of a turn end, and with a state of '
            'the session that cannot be read, the agent stops although its '
            'change has a blocking violation, and the person is shown why, '
            'that nothing was judged, and what to do', () async {
          final project = await setUpProject();
          final session = project.session('could-not-run');

          await session.start();
          await session.write('lib/feature.dart', assertion);
          final wrongInput = await session.turnEnd(
            input: jsonEncode({
              'session_id': 'could-not-run',
              'hook_event_name': 'SessionStart',
              'source': 'startup',
            }),
          );
          project.write(
            '.dart_tool/assay/sessions/s-could-not-run.json',
            'This is not the state of a session.',
          );
          final noState = await session.turnEnd();

          expect(
            wrongInput,
            letsTheAgentStopAndShowsThePerson(
              'assay gate: COULD NOT RUN - The hook input is the one of the '
              'event `SessionStart`, and not of `Stop`.\n'
              'The change of this turn was not judged.\n'
              'Next: check how the turn-end hook is wired: `assay gate --agent '
              'claude-code` reads the hook input of the turn end from standard '
              'input.',
            ),
          );
          expect(wrongInput.err, '${wrongInput.toPerson}\n');
          expect(
            noState,
            letsTheAgentStopAndShowsThePerson(
              allOf(
                startsWith(
                  'assay gate: COULD NOT RUN - The state of the session '
                  '`could-not-run` in `',
                ),
                contains('cannot be read'),
                endsWith(
                  '\nThe change of this turn was not judged.\n'
                  'Next: run `assay gate --scope changed --session '
                  'could-not-run` in the project to judge the change by hand.',
                ),
              ),
            ),
          );
          expect(noState.err, '${noState.toPerson}\n');
        });

        test('the turn-end hook answers the same when it is started through '
            'the Dart tool, in the form for a machine whose PATH lacks the '
            'directory of activated programs: `dart pub global run '
            'assay_cli:assay gate --agent claude-code`', () async {
          final project = await setUpProject();
          final session = project.session('dart-tool');

          await session.start();
          await session.write('lib/feature.dart', assertion);
          final blocked = await session.turnEnd(throughTheDartTool: true);

          expect(
            blocked,
            blocksWith(
              allOf(
                startsWith(
                  _head('FAIL', '1 blocking, 0 advisory, 1 changed file'),
                ),
                contains('lib/feature.dart\n  1:35 avoid_non_null_assertion: '),
                endsWith(
                  'Full report: '
                  '.dart_tool/assay/reports/gate-changed-s-dart-tool.txt',
                ),
              ),
            ),
          );
        });
      }
    });
  }

  group('the project judgement of the real program on the same fixture, '
      'with both engines:', () {
    test(
      '`assay gate --scope project` passes with the standing violations '
      'in the baseline, each of them known, and fails on a new one',
      () async {
        final project = await setUpProject();
        const judge = ['gate', '--scope', 'project', '--reporter', 'json'];

        final adopting = await project.assay(['baseline', 'update', '--add']);
        final passing = await project.assay(judge);
        project.write('lib/later.dart', assertion);
        final failing = await project.assay(judge);

        expect(adopting.exitCode, 0, reason: adopting.err);
        expect(passing.exitCode, 0, reason: passing.err);
        expect(jsonDecode(passing.out), containsPair('verdict', 'pass'));
        expect(_baselineOfEach(passing), [
          'known avoid_non_null_assertion lib/legacy.dart',
          'known unawaited_futures lib/legacy.dart',
        ]);
        expect(failing.exitCode, 1, reason: failing.err);
        expect(
          jsonDecode(failing.out),
          containsPair('failedBecause', ['blocking_violation']),
        );
        expect(_baselineOfEach(failing), [
          'new avoid_non_null_assertion lib/later.dart',
          'known avoid_non_null_assertion lib/legacy.dart',
          'known unawaited_futures lib/legacy.dart',
        ]);
      },
    );
  });
}
