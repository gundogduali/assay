/// The fixture project of the tests of the hooks, the sessions of Claude
/// Code that are the same wherever the changed files come from, played
/// once in no repository, and the project judgement of the real program on
/// the same fixture. See `../support/gate_hook_sessions.dart` for what the
/// tests of the hooks are and how their files share them.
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
import '../support/gate_hook_sessions.dart';
import '../support/gate_runs.dart';
import '../support/played_session.dart';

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
  final runs = GateHookRuns();

  group('the fixture project of the hooks', () {
    test('has assay_lints, by path, as its one development dependency, '
        'names neither the rules and the plugin nor the command-line '
        'program, and adopts the development variant of the recommended '
        'preset with nothing set of its own, no severity among it', () {
      final root = fixtureProject(hookedFixture);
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
      final project = await runs.setUpProject();

      expect(runs.program.command.existsSync(), isTrue);
      expect(
        p.isWithin(
          Directory.systemTemp.resolveSymbolicLinksSync(),
          runs.program.pubCache,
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

  sessionsGroup(
    inRepository: false,
    tests: () {
      // What follows is the same wherever the changed files come from, and
      // is played once.
      test('a blocking SDK lint blocks as a blocking rule does: one that the '
          'preset raises to a warning, with its how-to-fix line; once the '
          'future is awaited the agent stops without a word', () async {
        final project = await runs.setUpProject();
        final session = project.session('sdk-lint');

        await session.start();
        await session.write('lib/saving.dart', unawaitedSave);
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
                gateHead('FAIL', '1 blocking, 0 advisory, 1 changed file'),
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
        final project = await runs.setUpProject();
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
                gateHead(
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
          inOneLine(notJudged.fullReport),
          contains('lib/broken.dart [not judged * 1 compile error]'),
        );
        expect(
          judged,
          blocksWith(
            allOf(
              startsWith(
                gateHead('FAIL', '2 blocking, 0 advisory, 2 changed files'),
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
        final project = await runs.setUpProject();
        final session = project.session('advisory');

        await session.start();
        await session.write('lib/timeouts.dart', magicNumber);
        final handedOver = await session.turnEnd();
        final sameState = await session.turnEnd();

        expect(
          handedOver,
          handsOver(
            allOf(
              startsWith(
                gateHead('PASS', '0 blocking, 1 advisory, 1 changed file'),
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
        final project = await runs.setUpProject();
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
                gateHead(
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
        final project = await runs.setUpProject();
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
              gateHead(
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
        final project = await runs.setUpProject();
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
        final project = await runs.setUpProject();
        final session = project.session('dart-tool');

        await session.start();
        await session.write('lib/feature.dart', assertion);
        final blocked = await session.turnEnd(throughTheDartTool: true);

        expect(
          blocked,
          blocksWith(
            allOf(
              startsWith(
                gateHead('FAIL', '1 blocking, 0 advisory, 1 changed file'),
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
    },
  );

  group('the project judgement of the real program on the same fixture, '
      'with both engines:', () {
    test(
      '`assay gate --scope project` passes with the standing violations '
      'in the baseline, each of them known, and fails on a new one',
      () async {
        final project = await runs.setUpProject();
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
