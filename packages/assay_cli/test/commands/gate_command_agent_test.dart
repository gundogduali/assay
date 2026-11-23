/// The command `gate --agent claude-code`, the turn-end hook of that agent,
/// with assay's own engine for real and a standard analysis command that is
/// recorded: what it reads from the hook input, and what it answers the
/// agent with in each case. The same command with the real standard
/// analysis command is in `gate_command_fixture_test.dart`, and what it
/// answers when the gate fails again in the state the agent was last
/// blocked in is in `gate_command_same_state_test.dart`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/fixtures.dart';
import '../support/gate_runs.dart';
import '../support/json_values.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _session = 'abc123';

const _report = '.dart_tool/assay/reports/gate-changed-s-abc123.txt';

const _asHook = ['--agent', 'claude-code'];

/// A project in no repository, with a blocking violation of a rule of
/// assay in `lib/violating.dart` and in `lib/untouched.dart` and none in
/// `lib/clean.dart`, with [files] added or in place of those. No session
/// was observed in it.
Future<String> _unobservedProject([Map<String, String> files = const {}]) =>
    temporaryProject({
      ...publishablePackage,
      'analysis_options.yaml': adoptsCore,
      'lib/violating.dart': assertion,
      'lib/untouched.dart': assertion,
      'lib/clean.dart': 'int one() => 1;\n',
      ...files,
    });

/// The same project, in which the hook at session start has observed the
/// session [_session]: the session was observed from its start.
Future<String> _project([Map<String, String> files = const {}]) async {
  final root = await _unobservedProject(files);
  observe(root);
  return root;
}

/// Records in the session ledger of [session] that the agent wrote the
/// file of the project at [root] at [file], a path relative to the root
/// with forward slashes, as the hook after an edit does.
void _touch(String root, String file, {String session = _session}) {
  final path = p.joinAll([root, ...p.posix.split(file)]);
  recordFileTouch(
    projectRoot: root,
    touch: FileTouch(
      session: session,
      file: path,
      change: const FileWritten(existedBefore: true),
    ),
    means: ObservationMeans(
      configurationMark: markOf(root),
      now: () => theDayOfTheGate,
      git: hermeticGit,
    ),
  );
}

/// A standard analysis command that reports one advisory violation, of an
/// SDK lint, in `lib/clean.dart` of the project at [root].
RecordedRuns _advisory(String root) => RecordedRuns(
  stdout: reportOf([
    diagnostic(
      code: 'prefer_single_quotes',
      file: p.join(root, 'lib', 'clean.dart'),
    ),
  ]),
  exitCode: 1,
);

/// Runs `gate --agent claude-code` in the project at [root], as the hook
/// at turn end does, with [input] on standard input: the turn-end input of
/// the session [_session] unless given.
Future<GateRunOutcome> _hook(
  String root, {
  String? input,
  List<String> arguments = _asHook,
  RunSetup setup = const RunSetup(),
}) => runGate(
  root,
  arguments,
  input: input ?? claudeCodeTurnEndInput(),
  setup: setup,
);

/// What [run] printed on standard output, as the one JSON object a hook of
/// Claude Code may print there: on one line, with nothing around it.
Map<String, Object?> _decisionOf(GateRunOutcome run) {
  expect(run.out, allOf(startsWith('{'), endsWith('}\n')));
  expect(LineSplitter.split(run.out), hasLength(1));
  return jsonDecode(run.out) as Map<String, Object?>;
}

/// The reason [run] blocks the stop of the agent with.
String _reasonOf(GateRunOutcome run) {
  final decision = _decisionOf(run);
  expect(decision.keys, ['decision', 'reason']);
  expect(decision, containsPair('decision', 'block'));
  return jsonText(decision['reason']);
}

/// The text [run] hands to the agent without blocking its stop.
String _handedOverBy(GateRunOutcome run) {
  final decision = _decisionOf(run);
  expect(decision.keys, ['hookSpecificOutput']);
  final output = jsonObject(decision['hookSpecificOutput']);
  expect(output.keys, ['hookEventName', 'additionalContext']);
  expect(output, containsPair('hookEventName', 'Stop'));
  return jsonText(output['additionalContext']);
}

/// Expects that [run] let the agent stop and told it nothing.
void _expectSilent(GateRunOutcome run) {
  expect(run.exitCode, 0);
  expect(run.out, isEmpty);
  expect(run.err, isEmpty);
}

/// What [run] shows the person and hands to nobody else: the one JSON
/// object on standard output holds nothing but a message for the person,
/// and the hook ends with 0, which lets the agent stop.
String _shownToPersonAloneBy(GateRunOutcome run) {
  expect(run.exitCode, 0);
  final decision = _decisionOf(run);
  expect(decision.keys, ['systemMessage']);
  return jsonText(decision['systemMessage']);
}

const _couldNotRun = 'assay gate: COULD NOT RUN - ';

/// What the person is told to do when the gate could not judge the change
/// of the session [_session].
const _judgeByHand =
    'Next: run `assay gate --scope changed --session $_session` in the '
    'project to judge the change by hand.';

/// What the person is told to do when the hook is started with a command
/// line that is wrong.
const _correctTheCommand =
    'Next: correct the command of the turn-end hook, which is `assay gate '
    '--agent claude-code`.';

/// Expects that [run] could not run, for a reason that [reason] matches:
/// nothing for the agent, which may stop, and for the person a message of
/// three lines: that the gate could not run and why, that the change of
/// the turn was not judged, and [next].
void _expectCouldNotRun(GateRunOutcome run, Object reason, String next) {
  final message = _shownToPersonAloneBy(run);
  final lines = message.split('\n');
  expect(lines, hasLength(3));
  expect(lines.first, startsWith(_couldNotRun));
  expect(lines.first.substring(_couldNotRun.length), reason);
  expect(lines[1], 'The change of this turn was not judged.');
  expect(lines[2], next);
  expect(message, isNot(contains('Usage: ')));
  expect(message.length, lessThan(2000));
  expect(run.err, '$message\n');
}

void main() {
  group('gate --agent claude-code reads the hook input at turn end from '
      'standard input:', () {
    test('it judges the changed files of the session the input names, '
        'without a scope being named, and blocks the stop of the agent '
        'with the message of a gate that fails', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      _touch(root, 'lib/clean.dart', session: 'another');

      final run = await _hook(root);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      final reason = _reasonOf(run);
      expect(
        reason,
        startsWith(
          'assay gate: FAIL - scope: changed files - 1 blocking, 0 advisory, '
          '1 changed file\n',
        ),
      );
      expect(reason, contains('lib/violating.dart'));
      expect(reason, contains('avoid_non_null_assertion'));
      expect(reason, isNot(contains('lib/untouched.dart')));
      expect(reason, endsWith('\nFull report: $_report'));
      expect(fullReportOf(root, _report), contains('lib/violating.dart'));
    });

    test('it observes a session it is the first to see, as the hook at '
        'turn end, and leaves a session another hook saw first as it '
        'is', () async {
      final root = await _unobservedProject();
      _touch(root, 'lib/clean.dart', session: 'edited');

      await _hook(root);
      await _hook(root, input: claudeCodeTurnEndInput(session: 'edited'));

      SessionObserver? firstObserverOf(String session) => SessionObservation.of(
        SessionStore(root).read(session),
      )?.firstObservedBy;
      expect(firstObserverOf(_session), SessionObserver.turnEnd);
      expect(firstObserverOf('edited'), SessionObserver.afterEdit);
    });

    test('it lets the agent stop and says nothing when the gate passes '
        'with nothing new', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');

      _expectSilent(await _hook(root));
    });

    test('it hands what is new to the agent when the gate passes, without '
        'blocking its stop, once: the next call says nothing', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');

      final first = await _hook(
        root,
        setup: RunSetup(analysis: _advisory(root)),
      );
      final second = await _hook(
        root,
        setup: RunSetup(analysis: _advisory(root)),
      );

      expect(first.exitCode, 0);
      expect(first.err, isEmpty);
      final handedOver = _handedOverBy(first);
      expect(
        handedOver,
        startsWith(
          'assay gate: PASS - scope: changed files - 0 blocking, 1 advisory, '
          '1 changed file\n',
        ),
      );
      expect(handedOver, contains('prefer_single_quotes'));
      _expectSilent(second);
    });

    test('it judges on every call, also when the agent is already '
        'continuing because of an earlier block: an agent that has edited '
        'a changed file and still violates is blocked again, with the '
        'same answer', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final first = await _hook(root, setup: RunSetup(analysis: analysis));
      final continuing = <GateRunOutcome>[];
      for (var call = 0; call < 3; call++) {
        // What the agent leaves unchanged is in
        // `gate_command_same_state_test.dart`.
        File(
          p.join(root, 'lib', 'violating.dart'),
        ).writeAsStringSync('$assertion// Edited $call times more.\n');
        continuing.add(
          await _hook(
            root,
            input: claudeCodeTurnEndInput(alreadyContinuing: true),
            setup: RunSetup(analysis: analysis),
          ),
        );
      }

      for (final run in continuing) {
        expect(run.exitCode, 0);
        expect(_reasonOf(run), _reasonOf(first));
      }
      expect(analysis.calls, hasLength(4));
    });

    test('it blocks the stop on a configuration error, which is a gate '
        'that fails, with the error, its file and its key as the '
        'message', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  excluded:\n    - lib/legacy/**\n',
      });
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await _hook(root, setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      final reason = _reasonOf(run);
      expect(reason, startsWith('assay gate: FAIL'));
      expect(reason, contains('analysis_options.yaml'));
      expect(reason, contains('assay.excluded'));
      expect(reason, contains('The `assay:` key has no key `excluded`.'));
      expect(analysis.calls, isEmpty);
    });
  });

  group('gate --agent claude-code, where the packages of the project are '
      'not fetched, as after `flutter clean`, fails on the configuration '
      'error and says how to put it right:', () {
    const fetchThePackages =
        'Next: fetch the packages of the project with `flutter pub get` or '
        '`dart pub get` (the package `assay_lints`, which holds the '
        'presets, cannot be resolved). The gate judges again when the turn '
        'ends.';

    test('with no package configuration at all', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      File(p.join(root, '.dart_tool', 'package_config.json')).deleteSync();
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await _hook(root, setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 0);
      final reason = _reasonOf(run).split('\n');
      expect(
        reason.first,
        'assay gate: FAIL - scope: changed files - 1 configuration error, '
        'nothing is judged reliably',
      );
      expect(reason[1], fetchThePackages);
      expect(
        reason,
        containsAllInOrder([
          'analysis_options.yaml: include',
          '  The file `package:assay_lints/core.yaml` cannot be read.',
        ]),
      );
      expect(analysis.calls, isEmpty);
    });

    test('with a package configuration that does not hold the package of '
        'the presets', () async {
      final root = await _project({
        '.dart_tool/package_config.json': jsonEncode({
          'configVersion': 2,
          'packages': [
            {
              'name': 'temporary_project',
              'rootUri': '../',
              'packageUri': 'lib/',
              'languageVersion': '3.11',
            },
          ],
        }),
      });

      final run = await _hook(root);

      expect(_reasonOf(run).split('\n')[1], fetchThePackages);
    });

    test('where the project adopts the development variant of a preset, '
        'which cannot be compared with the preset the package ships', () async {
      final root = await _project({
        'analysis_options.yaml':
            'include: ${developmentVariantAddress('core')}\n',
      });
      File(p.join(root, '.dart_tool', 'package_config.json')).deleteSync();

      final reason = _reasonOf(await _hook(root)).split('\n');

      expect(reason[1], fetchThePackages);
      expect(
        reason,
        contains(
          startsWith('  This file is named like the preset `core`, and '),
        ),
      );
    });

    test('and says to correct the configuration where the package is '
        'resolved and another file cannot be read', () async {
      final root = await _project({
        'analysis_options.yaml': 'include: no_such_options.yaml\n',
      });

      expect(
        _reasonOf(await _hook(root)).split('\n')[1],
        'Next: correct the configuration errors. The gate judges again '
        'when the turn ends.',
      );
    });
  });

  group('gate --agent claude-code, when the gate could not run, lets the '
      'agent stop, hands it nothing and shows the person why nothing was '
      'judged:', () {
    test('on a hook input that is malformed', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      const checkTheWiring =
          'Next: check how the turn-end hook is wired: `assay gate --agent '
          'claude-code` reads the hook input of the turn end from standard '
          'input.';

      _expectCouldNotRun(
        await _hook(root, input: ''),
        startsWith('The hook input is not JSON'),
        checkTheWiring,
      );
      _expectCouldNotRun(
        await _hook(
          root,
          input: claudeCodeTurnEndInput(more: {'session_id': null}),
        ),
        'The hook input has no `session_id`.',
        checkTheWiring,
      );
      _expectCouldNotRun(
        await _hook(
          root,
          input: claudeCodeTurnEndInput(
            more: {'hook_event_name': 'SubagentStop'},
          ),
        ),
        'The hook input is the one of the event `SubagentStop`, and not of '
        '`Stop`.',
        checkTheWiring,
      );
    });

    test('when the standard analysis command gave no report', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final run = await _hook(
        root,
        setup: RunSetup(
          analysis: RecordedRuns(stderr: 'No pubspec.', exitCode: 64),
        ),
      );

      _expectCouldNotRun(
        run,
        'The standard analysis command gave no report (exit code 64: No '
        'pubspec.).',
        _judgeByHand,
      );
    });

    test('when the standard analysis command does not end within its '
        'time limit', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final run = await _hook(
        root,
        setup: RunSetup(
          secondEngine: (rules) => SecondEngine(
            rules: rules,
            run: (executable, arguments, {required workingDirectory}) =>
                Completer<ProgramRun>().future,
            timeLimit: const Duration(milliseconds: 40),
          ),
        ),
      );

      _expectCouldNotRun(
        run,
        'The standard analysis command did not end within 0.04 seconds and '
        'was stopped.',
        _judgeByHand,
      );
    });

    test('when the state of the session cannot be read', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      for (final file in Directory(
        p.join(root, '.dart_tool', 'assay', 'sessions'),
      ).listSync(recursive: true).whereType<File>()) {
        file.writeAsStringSync('not a state');
      }

      final run = await _hook(root);

      _expectCouldNotRun(
        run,
        allOf(
          startsWith('The state of the session `$_session` in `'),
          endsWith(
            'cannot be read: it is not JSON (Unexpected character). Remove '
            'the file to start the session anew.',
          ),
        ),
        _judgeByHand,
      );
    });

    test('when it is used wrongly: never with the exit code 2, which '
        'would block the stop with the usage as the reason', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final runs = {
        for (final arguments in [
          [..._asHook, '--session', _session],
          [..._asHook, '--scope', 'project'],
          [..._asHook, '--reporter', 'json'],
          [..._asHook, 'lib'],
          [..._asHook, '--no-such-option'],
          ['--agent=claude-code', '--no-such-option'],
        ])
          arguments.join(' '): await _hook(root, arguments: arguments),
      };

      for (final run in runs.values) {
        _expectCouldNotRun(run, isNotEmpty, _correctTheCommand);
      }
      GateRunOutcome runWith(String arguments) =>
          runs[arguments] ?? fail('No run with `$arguments`.');
      expect(
        _shownToPersonAloneBy(
          runWith('--agent claude-code --session abc123'),
        ).split('\n').first,
        '$_couldNotRun`--agent` takes the session from the hook input, and '
        'was given `--session` as well.',
      );
      expect(
        _shownToPersonAloneBy(
          runWith('--agent claude-code --scope project'),
        ).split('\n').first,
        '$_couldNotRun`--agent` judges the changed files of a session, and '
        'was given `--scope project`.',
      );
      expect(
        _shownToPersonAloneBy(
          runWith('--agent claude-code --reporter json'),
        ).split('\n').first,
        '$_couldNotRun`--agent` answers the agent in the protocol of its '
        'hooks, and was given `--reporter` as well.',
      );
    });

    test('when it names an agent assay has no agent adapter for, or none: '
        'no protocol is known to answer in, so the error goes to standard '
        'error in one line, with an exit code that is neither 2, which '
        'would block the stop, nor 0', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      for (final arguments in [
        ['--agent', 'another'],
        ['--agent=another'],
        ['--agent'],
      ]) {
        final run = await _hook(root, arguments: arguments);

        expect(run.exitCode, 3, reason: '$arguments');
        expect(run.out, isEmpty);
        expect(run.err, startsWith('assay could not run: '));
        expect(run.err, isNot(contains('Usage: ')));
        expect(LineSplitter.split(run.err), hasLength(1));
      }
    });
  });

  group('gate --agent claude-code tells the person, once in a session, '
      'that the session was not observed from its start, and answers the '
      'agent as it would without:', () {
    String seenLate(String byWhichHook) =>
        'assay gate: this session was first seen at 2026-11-22 10:00:00 '
        'UTC, by $byWhichHook, so commits made earlier in this session '
        'were not judged.\n'
        'To avoid this, wire the session-start hook (`assay session '
        'start`) and do not remove `.dart_tool/assay` during a session.';

    test('of a session it is the first to see, where the gate passes with '
        'nothing new: the person is shown the notice, the agent stops and '
        'is handed nothing, and the next turn end says nothing', () async {
      final root = await _unobservedProject();

      final first = await _hook(root);
      final second = await _hook(root);

      expect(_shownToPersonAloneBy(first), seenLate('the turn-end hook'));
      expect(first.err, isEmpty);
      _expectSilent(second);
      expect(
        ToldRecord.of(SessionStore(root).read(_session)).firstSeenLate,
        isTrue,
      );
    });

    test('of a session the hook after an edit saw first, where the gate '
        'fails: the stop is blocked with the reason it would have, the '
        'notice is in the same answer, and the next block is without '
        'it', () async {
      final root = await _unobservedProject();
      _touch(root, 'lib/violating.dart');

      final first = await _hook(root);
      File(
        p.join(root, 'lib', 'violating.dart'),
      ).writeAsStringSync('$assertion// Edited, and still violating.\n');
      final second = await _hook(root);

      expect(first.exitCode, 0);
      expect(first.err, isEmpty);
      final decision = _decisionOf(first);
      expect(decision.keys, ['decision', 'reason', 'systemMessage']);
      expect(decision, containsPair('decision', 'block'));
      expect(decision['systemMessage'], seenLate('the hook after an edit'));
      expect(decision['reason'], startsWith('assay gate: FAIL - '));
      expect(decision['reason'], isNot(contains('first seen')));
      expect(_reasonOf(second), decision['reason']);
    });

    test('where the gate passes with something new: what is new is handed '
        'to the agent as it would be, and the notice is in the same '
        'answer', () async {
      final root = await _unobservedProject();
      _touch(root, 'lib/clean.dart');

      final run = await _hook(root, setup: RunSetup(analysis: _advisory(root)));

      final decision = _decisionOf(run);
      expect(decision.keys, ['hookSpecificOutput', 'systemMessage']);
      expect(decision['systemMessage'], seenLate('the hook after an edit'));
      expect(
        decision['hookSpecificOutput'],
        containsPair('additionalContext', contains('prefer_single_quotes')),
      );
    });

    test('and tells nothing of a session the hook at session start '
        'observed', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      expect(_decisionOf(await _hook(root)).keys, ['decision', 'reason']);
      expect(
        ToldRecord.of(SessionStore(root).read(_session)),
        ToldRecord.nothing,
      );
    });

    test('a run by hand tells nothing of it and leaves the record as it '
        'is, so the person is still told at turn end', () async {
      final root = await _unobservedProject();
      _touch(root, 'lib/clean.dart');

      final byHand = await runGate(root, [
        '--scope',
        'changed',
        '--session',
        _session,
      ]);
      final hook = await _hook(root);

      expect(byHand.exitCode, 0);
      expect('${byHand.out}${byHand.err}', isNot(contains('first seen')));
      expect(_shownToPersonAloneBy(hook), seenLate('the hook after an edit'));
    });

    test('a gate that could not run has not told it: the notice comes '
        'with the next answer', () async {
      final root = await _unobservedProject();
      _touch(root, 'lib/violating.dart');

      final couldNotRun = await _hook(
        root,
        setup: RunSetup(
          analysis: RecordedRuns(stderr: 'No pubspec.', exitCode: 64),
        ),
      );
      final judged = await _hook(root);

      expect(
        _shownToPersonAloneBy(couldNotRun),
        allOf(startsWith(_couldNotRun), isNot(contains('first seen'))),
      );
      expect(
        _decisionOf(judged)['systemMessage'],
        seenLate('the hook after an edit'),
      );
    });
  });

  group('gate --agent claude-code tells the person that the hook after an '
      'edit failed in the session:', () {
    String failed(String howOften) =>
        'assay gate: the hook after an edit failed $howOften since this '
        'session was first seen; see `.dart_tool/assay/ledger.log`.';

    test('in one line with the count of its failures in the log since the '
        'session was first seen, once for each count', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');
      final log = HookLog(root, now: () => theDayOfTheGate)
        ..add(HookLog.afterEdit, 'The hook input is not JSON.')
        ..add(HookLog.afterEdit, 'The hook input is not JSON.');

      final first = await _hook(root);
      final second = await _hook(root);
      log.add(HookLog.afterEdit, 'The hook input has no `tool_name`.');
      final third = await _hook(root);

      expect(_shownToPersonAloneBy(first), failed('2 times'));
      _expectSilent(second);
      expect(_shownToPersonAloneBy(third), failed('3 times'));
    });

    test('and counts neither a failure from before the session was first '
        'seen nor one of another hook', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');
      HookLog(
        root,
        now: () => theDayOfTheGate.subtract(const Duration(minutes: 1)),
      ).add(HookLog.afterEdit, 'In an earlier session.');
      HookLog(
        root,
        now: () => theDayOfTheGate,
      ).add(HookLog.sessionStart, 'The hook input is not JSON.');

      _expectSilent(await _hook(root));
    });

    test('below the notice of a session that was not observed from its '
        'start, where both are to be told', () async {
      final root = await _unobservedProject();
      _touch(root, 'lib/clean.dart');
      HookLog(
        root,
        now: () => theDayOfTheGate,
      ).add(HookLog.afterEdit, 'The hook input is not JSON.');

      final lines = _shownToPersonAloneBy(await _hook(root)).split('\n');

      expect(lines, hasLength(3));
      expect(lines.first, contains('first seen at 2026-11-22 10:00:00 UTC'));
      expect(lines.last, failed('1 time'));
    });
  });

  group('gate --agent claude-code prints nothing but its answer on '
      'standard output:', () {
    test('a warning goes to standard error, and the answer stays the one '
        'JSON object', () async {
      final rules = RuleRegistry(const [AvoidNonNullAssertion()]);
      final root = await _project(presetPackageWith(rules, version: '0.0.1'));
      _touch(root, 'lib/violating.dart');

      final run = await _hook(root, setup: RunSetup(rules: rules));

      expect(run.exitCode, 0);
      expect(run.err, startsWith('warning: this program is assay_cli '));
      expect(_reasonOf(run), isNot(contains('warning')));
    });

    test('a full report that cannot be written goes to standard error, '
        'and the gate that fails blocks the stop all the same', () async {
      final root = await _project({'.dart_tool/assay/reports': 'no directory'});
      _touch(root, 'lib/violating.dart');

      final run = await _hook(root);

      expect(run.exitCode, 0);
      expect(
        run.err,
        startsWith('assay could not write the full report to `$_report`: '),
      );
      expect(_reasonOf(run), startsWith('assay gate: FAIL'));
    });

    test('`--scope changed` beside `--agent` says what it implies, and '
        'changes nothing', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final run = await _hook(
        root,
        arguments: [..._asHook, '--scope', 'changed'],
      );

      expect(run.exitCode, 0);
      expect(_reasonOf(run), startsWith('assay gate: FAIL - scope: changed'));
    });
  });

  group('only the turn-end hook of an agent records what was delivered:', () {
    test('a run by hand shows what the agent would be told and leaves the '
        'record of the session as it is, so that the agent is still '
        'handed it', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');
      const byHand = [
        '--scope',
        'changed',
        '--session',
        _session,
        '--reporter',
        'json',
      ];

      final first = await runGate(
        root,
        byHand,
        setup: RunSetup(analysis: _advisory(root)),
      );
      final second = await runGate(
        root,
        byHand,
        setup: RunSetup(analysis: _advisory(root)),
      );
      final hook = await _hook(
        root,
        setup: RunSetup(analysis: _advisory(root)),
      );
      final afterHook = await runGate(
        root,
        byHand,
        setup: RunSetup(analysis: _advisory(root)),
      );

      expect(messageOf(first.result).deliver, isTrue);
      expect(messageOf(second.result).deliver, isTrue);
      expect(_handedOverBy(hook), messageOf(first.result).text);
      // By hand, a person sees what the agent would be told now: nothing.
      expect(messageOf(afterHook.result).deliver, isFalse);
    });

    test('a round that fails records what it showed, so a gate that '
        'passes afterwards does not hand it over again', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');
      _touch(root, 'lib/violating.dart');

      final failing = await _hook(
        root,
        setup: RunSetup(analysis: _advisory(root)),
      );
      File(
        p.join(root, 'lib', 'violating.dart'),
      ).writeAsStringSync(assertionFixed);
      final passing = await _hook(
        root,
        setup: RunSetup(analysis: _advisory(root)),
      );

      expect(_reasonOf(failing), contains('prefer_single_quotes'));
      _expectSilent(passing);
    });
  });
}
