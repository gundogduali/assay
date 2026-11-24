/// The command `gate --scope changed`, the judgement at turn end, with
/// assay's own engine for real and a standard analysis command that is
/// recorded: where it takes the changed files from, which of them it
/// judges, which session it means and what it keeps for it.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/configuration_marks.dart';
import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _session = 'abc123';

const _report = '.dart_tool/assay/reports/gate-changed-s-abc123.txt';

const _changed = ['--scope', 'changed', '--reporter', 'json'];

/// A project in no repository, with a blocking violation of a rule of
/// assay in `lib/violating.dart` and in `lib/untouched.dart` and none in
/// `lib/clean.dart`, with [files] added or in place of those.
Future<String> _project([Map<String, String> files = const {}]) =>
    temporaryProject({
      ...publishablePackage,
      'analysis_options.yaml': adoptsCore,
      'lib/violating.dart': assertion,
      'lib/untouched.dart': assertion,
      'lib/clean.dart': 'int one() => 1;\n',
      ...files,
    });

/// Records in the session ledger of [session] that the agent wrote the
/// file of the project at [root] at [file], a path relative to the root
/// with forward slashes, as the hook after an edit does.
void _touch(
  String root,
  String file, {
  String session = _session,
  DateTime? at,
}) {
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
      now: () => at ?? theDayOfTheGate,
      git: hermeticGit,
    ),
  );
}

void main() {
  group('gate --scope changed, in a project in no repository, takes the '
      'changed files from the session ledger:', () {
    test('a touched file with a blocking violation fails the gate, and the '
        'result names the scope, the changed file and the path of the full '
        'report of the session', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      final run = await runGate(root, [..._changed, '--session', _session]);

      expect(run.exitCode, 1);
      expect(run.err, isEmpty);
      expect(run.result, containsPair('command', 'gate'));
      expect(run.result, containsPair('scope', 'changed'));
      expect(run.result, containsPair('verdict', 'fail'));
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(run.result, containsPair('report', {'path': _report}));
      expect(filesOf(run.result), ['lib/violating.dart judged changed']);
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/violating.dart:1:35',
      ]);
      final message = messageOf(run.result);
      expect(message.deliver, isTrue);
      expect(
        message.text,
        startsWith(
          'assay gate: FAIL - scope: changed files - 1 blocking, 0 advisory, '
          '1 changed file\n',
        ),
      );
    });

    test('the same file passes once it is fixed, with nothing to hand '
        'over', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      File(
        p.join(root, 'lib', 'violating.dart'),
      ).writeAsStringSync(assertionFixed);

      final run = await runGate(root, [..._changed, '--session', _session]);

      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(filesOf(run.result), ['lib/violating.dart judged changed']);
      expect(messageOf(run.result).deliver, isFalse);
    });

    test('a file with a blocking violation that the session did not touch '
        'does not matter at turn end', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');

      final run = await runGate(root, [..._changed, '--session', _session]);

      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/clean.dart judged changed']);
      expect(violationsOf(run.result), isEmpty);
    });

    test('a touched file that does not compile fails the gate and is '
        'listed as not judged', () async {
      final root = await _project({
        'lib/broken.dart': '$doesNotCompile$assertion',
      });
      _touch(root, 'lib/broken.dart');

      final run = await runGate(root, [..._changed, '--session', _session]);

      expect(run.exitCode, 1);
      expect(run.result, containsPair('failedBecause', ['compile_error']));
      expect(filesOf(run.result), ['lib/broken.dart not_judged changed']);
      expect(violationsOf(run.result), isEmpty);
    });
  });

  group('gate --scope changed runs the two engines on the changed files:', () {
    test('the standard analysis command is called once, with the changed '
        'files it judges and no other', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');
      _touch(root, 'lib/clean.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      await runGate(root, [
        ..._changed,
        '--session',
        _session,
      ], setup: RunSetup(analysis: analysis));

      expect(analysis.calls, hasLength(1));
      expect(analysis.calls.single.arguments, [
        'analyze',
        '--format=json',
        p.join(root, 'lib', 'clean.dart'),
        p.join(root, 'lib', 'violating.dart'),
      ]);
    });

    test('a blocking SDK lint in a changed file fails the gate, an advisory '
        'one is reported and does not, and what the command reports in a '
        'file that is not a changed file is left out', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');
      final clean = p.join(root, 'lib', 'clean.dart');
      final elsewhere = diagnostic(
        code: 'unawaited_futures',
        file: p.join(root, 'lib', 'untouched.dart'),
        severity: 'WARNING',
      );
      final advisoryOnly = RecordedRuns(
        stdout: reportOf([
          diagnostic(code: 'prefer_single_quotes', file: clean),
          elsewhere,
        ]),
        exitCode: 2,
      );
      final withBlocking = RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'unawaited_futures',
            file: clean,
            severity: 'WARNING',
          ),
        ]),
        exitCode: 2,
      );

      final advisory = await runGate(root, [
        ..._changed,
        '--session',
        _session,
      ], setup: RunSetup(analysis: advisoryOnly));
      final blocking = await runGate(root, [
        ..._changed,
        '--session',
        _session,
      ], setup: RunSetup(analysis: withBlocking));

      expect(advisory.exitCode, 0);
      expect(violationsOf(advisory.result), [
        'advisory sdk prefer_single_quotes lib/clean.dart:1:1',
      ]);
      expect(blocking.exitCode, 1);
      expect(violationsOf(blocking.result), [
        'blocking sdk unawaited_futures lib/clean.dart:1:1',
      ]);
    });
  });

  group('gate --scope changed, with no changed files,', () {
    test('passes with nothing to hand over, and runs no engine: neither '
        'engine is given an empty list, which would mean the whole '
        'project', () async {
      final root = await _project();
      observe(root);
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(root, [
        ..._changed,
        '--session',
        _session,
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 0);
      expect(run.result, containsPair('verdict', 'pass'));
      expect(run.result, containsPair('scope', 'changed'));
      expect(filesOf(run.result), isEmpty);
      expect(violationsOf(run.result), isEmpty);
      expect(messageOf(run.result).deliver, isFalse);
      expect(analysis.calls, isEmpty);
    });

    test('passes as well when every changed file is one the gate does not '
        'judge: a file that is not Dart, a file under .dart_tool/ and a '
        'file in an excluded path', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}analyzer:\n  exclude:\n    - lib/legacy/**\n',
        'README.md': '# A project\n',
        '.dart_tool/build/generated.dart': assertion,
        'lib/legacy/old.dart': assertion,
      });
      _touch(root, 'README.md');
      _touch(root, '.dart_tool/build/generated.dart');
      _touch(root, 'lib/legacy/old.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(root, [
        ..._changed,
        '--session',
        _session,
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 0);
      expect(filesOf(run.result), isEmpty);
      expect(analysis.calls, isEmpty);
    });
  });

  group('gate --scope changed, on a configuration error,', () {
    test('fails with the exit code 2 and the error as the message, and '
        'judges nothing', () async {
      final root = await _project({
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  excluded:\n    - lib/legacy/**\n',
      });
      _touch(root, 'lib/violating.dart');
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(root, [
        ..._changed,
        '--session',
        _session,
      ], setup: RunSetup(analysis: analysis));

      expect(run.exitCode, 2);
      expect(run.result, containsPair('verdict', 'fail'));
      expect(
        run.result,
        containsPair('failedBecause', ['configuration_error']),
      );
      expect(analysis.calls, isEmpty);
      final message = messageOf(run.result);
      expect(message.deliver, isTrue);
      expect(message.text, contains('The `assay:` key has no key `excluded`.'));
    });
  });

  group('gate observes the session it judges as the turn-end hook of an '
      'agent, and only then:', () {
    test('a session the hook sees first is recorded as first observed '
        'then, with its baseline mark, in the per-session store', () async {
      final root = await _project();
      final seen = DateTime.utc(2026, 11, 22, 15, 30);
      Future<GateRunOutcome> atTurnEnd(DateTime now) => runGate(
        root,
        ['--agent', 'claude-code'],
        input: claudeCodeTurnEndInput(session: 'new'),
        setup: RunSetup(now: now),
      );

      await atTurnEnd(seen);
      await atTurnEnd(seen.add(const Duration(hours: 1)));

      final state = SessionStore(root).read('new');
      expect(SessionObservation.of(state)?.firstObserved, seen);
      expect(BaselineMark.of(state), isNotNull);
    });

    test('a session the hook after an edit observed first keeps its first '
        'observation', () async {
      final root = await _project();
      final first = DateTime.utc(2026, 11, 22, 9);
      _touch(root, 'lib/clean.dart', at: first);

      await runGate(root, [
        '--agent',
        'claude-code',
      ], input: claudeCodeTurnEndInput());

      expect(
        SessionObservation.of(SessionStore(root).read(_session))?.firstObserved,
        first,
      );
    });
  });

  group('gate --scope changed reads the record of what the turn-end hook '
      'delivered in the session, and leaves it as it is:', () {
    test('an advisory violation is to be handed over until the hook has '
        'handed it over, and then no more', () async {
      final root = await _project();
      _touch(root, 'lib/clean.dart');
      RecordedRuns advisory() => RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'prefer_single_quotes',
            file: p.join(root, 'lib', 'clean.dart'),
          ),
        ]),
        exitCode: 1,
      );
      Future<GateRunOutcome> byHand([String session = _session]) => runGate(
        root,
        [..._changed, '--session', session],
        setup: RunSetup(analysis: advisory()),
      );
      Set<String> delivered() =>
          DeliveredRecord.of(SessionStore(root).read(_session)).keys;

      final first = await byHand();
      final second = await byHand();
      final nothingYet = delivered();
      final hook = await runGate(
        root,
        ['--agent', 'claude-code'],
        input: claudeCodeTurnEndInput(),
        setup: RunSetup(analysis: advisory()),
      );
      final third = await byHand();
      observe(root, session: 'another');
      final other = await byHand('another');

      expect(first.exitCode, 0);
      expect(messageOf(first.result).deliver, isTrue);
      expect(messageOf(first.result).text, contains('prefer_single_quotes'));
      expect(messageOf(second.result).deliver, isTrue);
      expect(nothingYet, isEmpty);
      expect(hook.exitCode, 0);
      expect(hook.out, contains('prefer_single_quotes'));
      expect(third.exitCode, 0);
      expect(messageOf(third.result).deliver, isFalse);
      expect(delivered(), hasLength(1));
      // Another session has a record of its own, and no changed file here.
      expect(messageOf(other.result).deliver, isFalse);
      expect(filesOf(other.result), isEmpty);
    });
  });

  group('gate --scope changed, run by hand,', () {
    test('takes the session from --session', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart', session: 'first');
      _touch(
        root,
        'lib/clean.dart',
        session: 'second',
        at: theDayOfTheGate.add(const Duration(hours: 1)),
      );

      final run = await runGate(root, [..._changed, '--session', 'first']);

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/violating.dart judged changed']);
      expect(
        run.result,
        containsPair('report', {
          'path': '.dart_tool/assay/reports/gate-changed-s-first.txt',
        }),
      );
    });

    test('uses the most recently observed session when it is given '
        'none', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart', session: 'first');
      _touch(
        root,
        'lib/clean.dart',
        session: 'second',
        at: theDayOfTheGate.add(const Duration(hours: 1)),
      );

      final run = await runGate(root, _changed);

      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/clean.dart judged changed']);
      expect(
        run.result,
        containsPair('report', {
          'path': '.dart_tool/assay/reports/gate-changed-s-second.txt',
        }),
      );
    });

    test('exits with 2 and says what to do when there is nothing to tell '
        'the change by: no repository, and no session was ever '
        'observed', () async {
      final root = await _project();

      final run = await runGate(root, _changed);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        unbroken(run.err),
        startsWith(
          '`gate --scope changed` has no change to judge: the project is in '
          'no git repository, and no session of an agent was observed in '
          'it. Name the session with `--session`, judge the change since a '
          'mark or a commit with `--since` or `--base`, or run `assay gate` '
          'to judge the whole project. ',
        ),
      );
      expect(run.err, contains('Usage: assay gate [arguments]'));
    });

    test('exits with 2 for a session that no hook of an agent has '
        'started, names the session that is known and starts none: after '
        'the session `real` failed, `--session reall` does not pass, and '
        'the next run without `--session` judges `real` again', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart', session: 'real');

      final failing = await runGate(root, [..._changed, '--session', 'real']);
      final mistyped = await runGate(root, [..._changed, '--session', 'reall']);
      final next = await runGate(root, _changed);

      expect(failing.exitCode, 1);
      expect(mistyped.exitCode, 2);
      expect(mistyped.out, isEmpty);
      expect(
        unbroken(mistyped.err),
        startsWith(
          '`--session reall` names no session that is known in this '
          'project. The session that is known is `real`. Only a hook of an '
          'agent starts a session; a run by hand judges one that is known, '
          'and the most recently observed one when it is given none. ',
        ),
      );
      expect(mistyped.err, contains('Usage: assay gate [arguments]'));
      expect(
        [for (final state in SessionStore(root).sessions()) state.session],
        ['real'],
      );
      expect(next.exitCode, 1);
      expect(
        next.result,
        containsPair('report', {
          'path': '.dart_tool/assay/reports/gate-changed-s-real.txt',
        }),
      );
    });

    test('exits with 2 for a session it is given where no session is '
        'known, says so, and starts none', () async {
      final root = await _project();

      final run = await runGate(root, [..._changed, '--session', 'reall']);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        unbroken(run.err),
        startsWith(
          '`--session reall` names no session that is known in this '
          'project. No session is known in it. Only a hook of an agent '
          'starts a session; ',
        ),
      );
      expect(SessionStore(root).sessions(), isEmpty);
    });

    test('names the sessions that are known with the most recently '
        'observed one first, and five of them at the most', () async {
      final root = await _project();
      for (var index = 1; index <= 7; index++) {
        observe(
          root,
          session: 'session-$index',
          at: theDayOfTheGate.add(Duration(minutes: index)),
        );
      }

      final run = await runGate(root, [..._changed, '--session', 'other']);

      expect(run.exitCode, 2);
      expect(
        unbroken(run.err),
        contains(
          'The sessions that are known, the most recently observed one '
          'first, are `session-7`, `session-6`, `session-5`, `session-4`, '
          '`session-3` and 2 more. ',
        ),
      );
    });

    test('never changes which session is the most recently observed, nor '
        'anything else the per-session store holds', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart', session: 'first');
      _touch(
        root,
        'lib/clean.dart',
        session: 'second',
        at: theDayOfTheGate.add(const Duration(hours: 1)),
      );
      Map<String, String> stored() => filesBelow(
        p.joinAll([root, ...p.posix.split(SessionStore.directory)]),
        isLeftOut: (path) => path.endsWith('.lock'),
      );
      final before = stored();

      final run = await runGate(root, [
        ..._changed,
        '--session',
        'first',
      ], setup: RunSetup(now: theDayOfTheGate.add(const Duration(hours: 2))));

      expect(run.exitCode, 1);
      expect(mostRecentlyObservedSession(root), 'second');
      expect(stored(), before);
    });

    test('exits with 2 when the session it is given has no name', () async {
      final root = await _project();

      final run = await runGate(root, [..._changed, '--session', '']);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(run.err, startsWith('`--session` names no session.'));
    });

    test('exits with 2 when a session is named for the project '
        'judgement, which is of no session', () async {
      final root = await _project();

      final run = await runGate(root, ['--session', _session]);

      expect(run.exitCode, 2);
      expect(run.out, isEmpty);
      expect(
        run.err,
        startsWith(
          '`--session` names the session whose changed files are judged, '
          'and belongs to `--scope changed`.',
        ),
      );
    });
  });

  group('gate --scope changed writes for a person', () {
    test('the full report of the gate, and below it where the changed '
        'files came from and where the full report is', () async {
      final root = await _project({'README.md': '# A project\n'});
      _touch(root, 'lib/violating.dart');
      _touch(root, 'README.md');

      final run = await runGate(root, ['--scope', 'changed']);

      expect(run.exitCode, 1);
      expect(run.out, '''
assay gate * core * 11 rules * 1 changed file

lib/violating.dart                       [1]
  x 1:35  avoid_non_null_assertion

Rules
  avoid_non_null_assertion  [x1 blocking]
    The '!' operator throws at run time when the value is null.
    -> Handle the null case: test for null, or use '??', '?.' or a null-check
       pattern.

x FAIL  1 blocking * 0 advisory * 1 of 1 file
  Next: fix the blocking violations, then run `assay gate --scope changed`
        again.

  Changed files: from the session ledger of the session `abc123`, as the project
  is in no git repository. 1 changed file, 1 judged: the Dart files that the
  configuration does not exclude. The other files of the change: 1 that is no
  Dart file.
  Full report: $_report
''');
      expect(widestLine(run.out), lessThanOrEqualTo(80));
    });

    test('the same in the full report, which closes with the timings', () async {
      final root = await _project();
      _touch(root, 'lib/violating.dart');

      await runGate(root, [..._changed, '--session', _session]);

      expect(
        unbroken(fullReportOf(root, _report)),
        matches(
          RegExp(
            r'^assay gate \* core \* 11 rules \* 1 changed file .* '
            'Changed files: from the session ledger of the session `abc123`, '
            r'as the project is in no git repository\. 1 changed file, 1 '
            r'judged: the Dart files that the configuration does not exclude\. '
            r"Timings: assay's engine \d+\.\d s \* cross-file pass \d+\.\d s "
            r'\* standard analysis command '
            r'\d+\.\d s \* merge \d+\.\d s \* total \d+\.\d s $',
          ),
        ),
      );
    });

    test('the same counts under the same names in the first line of the '
        'full report, in what it says of the changed files and in the '
        'message, where the one changed Dart file does not compile: one '
        'changed file, none judged, one not judged', () async {
      final root = await _project({
        'lib/broken.dart': doesNotCompile,
        'README.md': '# A project\n',
      });
      _touch(root, 'lib/broken.dart');
      _touch(root, 'README.md');

      final run = await runGate(root, [..._changed, '--session', _session]);

      final report = unbroken(fullReportOf(root, _report));
      expect(
        report,
        startsWith('assay gate * core * 11 rules * 1 changed file '),
      );
      expect(
        report,
        contains(
          'x FAIL 0 blocking * 0 advisory * 0 of 0 files * 1 not judged ',
        ),
      );
      expect(
        report,
        contains(
          'is in no git repository. 1 changed file, 0 judged, 1 not judged: '
          'the Dart files that the configuration does not exclude. The '
          'other files of the change: 1 that is no Dart file. ',
        ),
      );
      expect(
        messageOf(run.result).text,
        startsWith(
          'assay gate: FAIL - scope: changed files - 0 blocking, 0 advisory, '
          '1 file not judged, 1 changed file\n',
        ),
      );
    });

    test('that nothing changed, when no file did', () async {
      final root = await _project();
      observe(root);

      final run = await runGate(root, [
        '--scope',
        'changed',
        '--session',
        _session,
      ]);

      expect(run.exitCode, 0);
      expect(run.out, '''
assay gate * core * 11 rules * 0 changed files

ok PASS  0 blocking * 0 advisory * 0 of 0 files

  Changed files: from the session ledger of the session `abc123`, as the project
  is in no git repository. None changed.
  Full report: $_report
''');
    });
  });

  group('gate --scope changed edits no source file and applies no fix:', () {
    test('after a run, every file of the project outside .dart_tool/assay/ '
        'is as it was, and what it wrote is the full report and the state '
        'of the session', () async {
      final root = await _project({'lib/broken.dart': doesNotCompile});
      _touch(root, 'lib/violating.dart');
      _touch(root, 'lib/broken.dart');
      bool isOwn(String path) => path.startsWith('.dart_tool/assay/');
      final before = filesBelow(root, isLeftOut: isOwn);
      final ownBefore = filesBelow(root).keys.where(isOwn).toSet();

      final run = await runGate(root, [..._changed, '--session', _session]);

      expect(run.exitCode, 1);
      expect(filesBelow(root, isLeftOut: isOwn), before);
      expect(filesBelow(root).keys.where(isOwn).toSet().difference(ownBefore), {
        _report,
      });
    });
  });
}
