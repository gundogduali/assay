/// The second engine without a program started: what it makes of the
/// output of the standard analysis command, recorded or written by hand,
/// and what it starts the command with.
library;

import 'dart:async';
import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/memory_project.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/test_rules.dart';
import '../support/violations.dart';

void main() {
  group('the second engine, on the recorded output of the standard analysis '
      'command for a project with a syntax error, an SDK lint raised to '
      'warning, a warning of the analyzer, an SDK lint at info and a '
      'violation of a rule of assay,', () {
    late SecondEngineResult result;

    setUpAll(() async {
      final project = memoryProjectOfRecordedFixture();
      final runs = RecordedRuns(stdout: reportIn(project.root), exitCode: 3);
      result = await _judged(project, runs);
    });

    test('takes a diagnostic of error severity as a compile error', () {
      expect(
        {
          for (final error in result.compileErrors)
            '${error.code} ${error.file}:${error.range}: ${error.message}',
        },
        {"expected_token lib/broken.dart:2:10-2:11: Expected to find ';'."},
      );
    });

    test('takes a diagnostic of warning severity as a blocking violation, '
        "whether it is an SDK lint that the project's options file raised "
        "or a warning of the analyzer's own, and one of info severity as "
        'an advisory violation, each from the source sdk and under its '
        'code as the rule name', () {
      expect(
        {
          for (final violation in result.violations)
            '${violation.tier.name} ${violation.source.key} '
                '${violation.rule} ${violation.file}:${violation.range}',
        },
        containsAll({
          'blocking sdk unawaited_futures lib/blocking.dart:4:3-4:7',
          'blocking sdk unused_local_variable lib/own_warning.dart:2:9-2:15',
          'advisory sdk prefer_single_quotes lib/advisory.dart:1:18-1:25',
        }),
      );
    });

    test('collapses what the command wrote twice to one, and gives the '
        'violations in the order of their files', () {
      expect(result.compileErrors, hasLength(1));
      expect(
        [
          for (final violation in result.violations)
            if (violation.rule != 'avoid_non_null_assertion')
              '${violation.rule} ${violation.file}',
        ],
        [
          'prefer_single_quotes lib/advisory.dart',
          'unawaited_futures lib/blocking.dart',
          'unused_local_variable lib/own_warning.dart',
        ],
      );
    });

    test('drops the diagnostic whose code is the name of a rule of assay: '
        "assay's own engine judges that rule", () {
      expect(
        result.violations.map((violation) => violation.rule),
        isNot(contains('avoid_non_null_assertion')),
      );
      expect(result.violations, hasLength(3));
    });

    test("carries the command's message, and its correction text as how to "
        'fix', () {
      final violation = result.violations.firstWhere(
        (violation) => violation.rule == 'unawaited_futures',
      );

      expect(
        violation.message,
        "Missing an 'await' for the 'Future' computed by this expression.",
      );
      expect(
        violation.howToFix,
        "Try adding an 'await' or wrapping the expression with 'unawaited'.",
      );
    });

    // The digests were computed outside assay, with another implementation
    // of SHA-256, from the text of the line each violation starts on.
    test("gives each violation a fingerprint built as for assay's rules: of "
        'its rule name, its file, the line it starts on and its ordinal', () {
      expect(
        {
          for (final violation in result.violations)
            if (violation.rule != 'avoid_non_null_assertion')
              violation.rule: (
                violation.fingerprint.rule,
                violation.fingerprint.file,
                violation.fingerprint.lineDigest,
                violation.fingerprint.ordinal,
                violation.fingerprint.published,
              ),
        },
        {
          // The line is `  save();`.
          'unawaited_futures': (
            'unawaited_futures',
            'lib/blocking.dart',
            '7ac6eece0f8be9254c668d53ed6576809c2fe4bf50df041f2d4c8a00699557ca',
            0,
            '2c76ded179b4a363bcb73bebcea8d816c43c1e334703ff92def0f012774313fc',
          ),
          // The line is `  final unused = 41;`.
          'unused_local_variable': (
            'unused_local_variable',
            'lib/own_warning.dart',
            '813563df0bce1bb96f2730b31da6d16b828b5dec0fd62e6622c396b841087d84',
            0,
            '5e60bfcecf7d53ec480b771d8ccd3fef010f5e7aedfd8985221b99caef3cdcc1',
          ),
          // The line is `const greeting = "hello";`.
          'prefer_single_quotes': (
            'prefer_single_quotes',
            'lib/advisory.dart',
            'c163e4c2e2b6c88306361c062c527f99162cd6abc6671e9cc4bbfe874e247eb3',
            0,
            'c3091ac72d57fb1c708600108ede854cf4a2eecb1b834032b6e92fcfe69f8326',
          ),
        },
      );
    });
  });

  group('the second engine says that the standard analysis command could '
      'not be run, and returns no result,', () {
    test('when the command cannot be started', () async {
      final outcome = await SecondEngine(
        rules: ruleRegistry,
        run: (executable, arguments, {required workingDirectory}) =>
            throw ProcessException(executable, arguments, 'No such file'),
      ).judge(memoryProject({'lib/a.dart': 'int one = 1;\n'}));

      expect(
        outcome,
        isA<SecondEngineFailure>().having(
          (failure) => failure.reason,
          'reason',
          allOf(contains('could not be started'), contains('No such file')),
        ),
      );
    });

    test('when the command writes no report, with what it wrote on standard '
        'error instead', () async {
      final failure = await _failed(
        RecordedRuns(
          stderr: "Directory or file doesn't exist: lib/none.dart\n",
          exitCode: 64,
        ),
      );

      expect(
        failure.reason,
        allOf(
          contains('gave no report'),
          contains('exit code 64'),
          contains("Directory or file doesn't exist: lib/none.dart"),
        ),
      );
    });

    test('when the report is cut off', () async {
      final failure = await _failed(
        RecordedRuns(stdout: '{"version":1,"diagnostics":[{"code":"unus'),
      );

      expect(failure.reason, contains('could not be read'));
    });

    test('when the report has no list of diagnostics', () async {
      final failure = await _failed(RecordedRuns(stdout: '{"version":1}\n'));

      expect(failure.reason, contains('could not be read'));
    });

    test('when the report is of a version the second engine does not '
        'know', () async {
      final failure = await _failed(
        RecordedRuns(stdout: '{"version":2,"diagnostics":[]}\n'),
      );

      expect(
        failure.reason,
        allOf(contains('could not be read'), contains('version 2')),
      );
    });

    test('when a diagnostic of the report lacks a part', () async {
      final failure = await _failed(
        RecordedRuns(
          stdout: reportOf([
            {'code': 'unused_local_variable', 'severity': 'WARNING'},
          ]),
        ),
      );

      expect(failure.reason, contains('could not be read'));
    });

    test('when a diagnostic has a severity that is none of error, warning '
        'and info', () async {
      final failure = await _failed(
        RecordedRuns(
          stdout: reportOf([
            diagnostic(code: 'a_code', file: '/a.dart', severity: 'FATAL'),
          ]),
        ),
      );

      expect(
        failure.reason,
        allOf(contains('could not be read'), contains('FATAL')),
      );
    });

    test('when the command ends with an exit code that is none of a '
        'finished analysis, although it wrote a report', () async {
      final failure = await _failed(
        RecordedRuns(stdout: reportOf([]), exitCode: 70),
      );

      expect(failure.reason, contains('exit code 70'));
    });

    test('as an exception that says in one line that it is the standard '
        'analysis command that failed', () async {
      final failure = await _failed(RecordedRuns(exitCode: 64));

      expect(failure, isA<Exception>());
      expect('$failure', startsWith('The standard analysis command '));
      expect('$failure', isNot(contains('\n')));
    });
  });

  group('the second engine runs the standard analysis command once, with '
      'its machine-readable report asked for, in the project root,', () {
    test('on the whole project when it is given no files', () async {
      final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
      final runs = RecordedRuns(stdout: reportOf([]));

      await _judged(project, runs);

      expect(runs.calls, hasLength(1));
      expect(runs.calls.single.executable, Platform.resolvedExecutable);
      expect(runs.calls.single.arguments, ['analyze', '--format=json']);
      expect(runs.calls.single.directory, project.root);
    });

    test('on the files it is given, each named once by its absolute '
        'path', () async {
      final project = memoryProject({
        'lib/a.dart': 'int one = 1;\n',
        'lib/b.dart': 'int two = 2;\n',
        'lib/c.dart': 'int three = 3;\n',
      });
      final runs = RecordedRuns(stdout: reportOf([]));

      await _judged(
        project,
        runs,
        files: [
          project.absolutePath('lib/b.dart'),
          'lib/a.dart',
          project.absolutePath('lib/b.dart'),
        ],
      );

      expect(runs.calls, hasLength(1));
      expect(runs.calls.single.arguments, [
        'analyze',
        '--format=json',
        project.absolutePath('lib/b.dart'),
        project.absolutePath('lib/a.dart'),
      ]);
      expect(runs.calls.single.directory, project.root);
    });

    test('and not at all when the list of files is empty: there is nothing '
        'to report on, and the command would take no file to mean the whole '
        'project', () async {
      final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
      final runs = RecordedRuns(stdout: reportOf([]));

      final result = await _judged(project, runs, files: []);

      expect(runs.calls, isEmpty);
      expect(result.compileErrors, isEmpty);
      expect(result.violations, isEmpty);
    });

    test('with the Dart program it is told to use', () async {
      final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
      final runs = RecordedRuns(stdout: reportOf([]));

      await SecondEngine(
        rules: ruleRegistry,
        dartExecutable: '/sdk/bin/dart',
        run: runs.run,
      ).judge(project);

      expect(runs.calls.single.executable, '/sdk/bin/dart');
    });
  });

  group('the second engine returns how long the call took', () {
    Future<ProgramRun> slowly(ProgramRun gives) =>
        Future.delayed(const Duration(milliseconds: 40), () => gives);

    test('with a result', () async {
      final outcome = await SecondEngine(
        rules: ruleRegistry,
        run: (_, _, {required workingDirectory}) =>
            slowly((exitCode: 0, stdout: reportOf([]), stderr: '')),
      ).judge(memoryProject({'lib/a.dart': 'int one = 1;\n'}));

      expect(outcome, isA<SecondEngineResult>());
      expect(outcome.duration, greaterThanOrEqualTo(_runTime));
    });

    test('with a failure', () async {
      final outcome = await SecondEngine(
        rules: ruleRegistry,
        run: (_, _, {required workingDirectory}) =>
            slowly((exitCode: 64, stdout: '', stderr: '')),
      ).judge(memoryProject({'lib/a.dart': 'int one = 1;\n'}));

      expect(outcome, isA<SecondEngineFailure>());
      expect(outcome.duration, greaterThanOrEqualTo(_runTime));
    });
  });

  group('the second engine names a file by its path relative to the project '
      'root, with forward slashes,', () {
    test('in a directory below the root', () async {
      final project = memoryProject({'lib/src/deep/a.dart': 'int one = 1;\n'});
      final runs = RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'a_lint',
            file: project.absolutePath('lib/src/deep/a.dart'),
          ),
          diagnostic(
            code: 'an_error',
            file: project.absolutePath('lib/src/deep/a.dart'),
            severity: 'ERROR',
          ),
        ]),
      );

      final result = await _judged(project, runs);

      expect(result.violations.single.file, 'lib/src/deep/a.dart');
      expect(result.violations.single.fingerprint.file, 'lib/src/deep/a.dart');
      expect(result.compileErrors.single.file, 'lib/src/deep/a.dart');
    });

    // The command names a file by the path behind every link, whatever the
    // path it was started in.
    test('also when the project root is reached through a link and the command '
        'names the file by the path behind the link', () async {
      final behind = await temporaryProject({
        'lib/a.dart': 'const greeting = "hello";\n',
      });
      final links = await Directory.systemTemp.createTemp('assay_links_');
      addTearDown(() => links.delete(recursive: true));
      final link = await Link(p.join(links.path, 'project')).create(behind);
      final project = Project(link.path);
      final runs = RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'prefer_single_quotes',
            file: p.join(behind, 'lib', 'a.dart'),
          ),
        ]),
      );

      final result = await _judged(project, runs);

      expect(p.equals(project.root, behind), isFalse);
      expect(result.violations.single.file, 'lib/a.dart');
      // The line is `const greeting = "hello";`: the file was read.
      expect(
        result.violations.single.fingerprint.lineDigest,
        'c163e4c2e2b6c88306361c062c527f99162cd6abc6671e9cc4bbfe874e247eb3',
      );
    }, testOn: '!windows');
  });

  group('the second engine, for a diagnostic without a correction '
      'text,', () {
    test('returns a violation whose how-to-fix is empty', () async {
      final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
      final runs = RecordedRuns(
        stdout: reportOf([
          diagnostic(code: 'a_lint', file: project.absolutePath('lib/a.dart')),
        ]),
      );

      final result = await _judged(project, runs);

      expect(result.violations.single.howToFix, isEmpty);
    });
  });

  group('the second engine, for two violations of one SDK lint on lines of '
      'the same text in one file,', () {
    test('counts them in source order, whatever the order the command '
        'wrote them in', () async {
      final project = memoryProject({
        'lib/twins.dart': 'const a = "x";\n\n  const  a = "x";\n',
      });
      final file = project.absolutePath('lib/twins.dart');
      final runs = RecordedRuns(
        stdout: reportOf([
          diagnostic(
            code: 'prefer_single_quotes',
            file: file,
            at: rangeAt(3, 1, 2),
          ),
          diagnostic(code: 'prefer_single_quotes', file: file),
        ]),
      );

      final result = await _judged(project, runs);

      // The digests were computed outside assay; the normalised text of
      // both lines is `const a = "x";`.
      expect(
        [
          for (final violation in result.violations)
            (violation.range.startLine, violation.fingerprint.published),
        ],
        [
          (
            1,
            '7bd9d16312f981895e74b4bf1b42af72633ca46a043ac1a9aa672825335610e0',
          ),
          (
            3,
            '3ff8e68f77faf93541d15419bcc1ba07e9f2a5a14fcfe95b79f1de0eed6abd44',
          ),
        ],
      );
    });
  });

  group('the second engine gives the standard analysis command a time '
      'limit, and says that the command could not be run', () {
    test(
      'when the command has not ended within the limit: a command that '
      'hangs never holds the gate, and is never taken for a result',
      () async {
        final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
        final never = Completer<ProgramRun>();
        final watch = Stopwatch()..start();

        final outcome = await SecondEngine(
          rules: ruleRegistry,
          run: (executable, arguments, {required workingDirectory}) =>
              never.future,
          timeLimit: const Duration(milliseconds: 40),
        ).judge(project);

        expect(
          outcome,
          isA<SecondEngineFailure>().having(
            (failure) => failure.reason,
            'reason',
            'The standard analysis command did not end within 0.04 seconds '
                'and was stopped.',
          ),
        );
        expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      },
    );

    test(
      'and ends the program it started when the limit is reached',
      () async {
        final root = await temporaryProject({'lib/a.dart': 'int one = 1;\n'});
        final started = File(p.join(root, 'started'));
        // A program that says which process it is and then hangs.
        final hangs = File(p.join(root, 'hangs.sh'))
          ..writeAsStringSync(
            '#!/bin/sh\necho \$\$ > "${started.path}"\nexec sleep 60\n',
          );
        Process.runSync('chmod', ['+x', hangs.path]);
        final project = Project(root);
        addTearDown(project.dispose);

        final outcome = await SecondEngine(
          rules: ruleRegistry,
          dartExecutable: hangs.path,
          timeLimit: const Duration(seconds: 2),
        ).judge(project);

        expect(
          outcome,
          isA<SecondEngineFailure>().having(
            (failure) => failure.reason,
            'reason',
            contains('did not end within 2 seconds'),
          ),
        );
        final process = started.readAsStringSync().trim();
        // The program is gone: no signal can be sent to it any more.
        var gone = false;
        for (var tries = 0; tries < 50 && !gone; tries++) {
          gone = Process.runSync('kill', ['-0', process]).exitCode != 0;
          if (!gone) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        }
        expect(gone, isTrue, reason: 'The process $process still runs.');
      },
      testOn: '!windows',
    );

    test('and does not wait for a process that the command left behind when '
        'it ended and that still holds its output open: what the command '
        'wrote is its report', () async {
      final root = await temporaryProject({'lib/a.dart': 'int one = 1;\n'});
      final left = File(p.join(root, 'left'));
      // A program that reports nothing, and leaves a process behind
      // that holds on to its standard output for a minute.
      final leaves = File(p.join(root, 'leaves.sh'))
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'sleep 62 &\n'
          'echo \$! > "${left.path}"\n'
          "echo '{\"version\":1,\"diagnostics\":[]}'\n",
        );
      Process.runSync('chmod', ['+x', leaves.path]);
      final project = Project(root);
      addTearDown(project.dispose);
      addTearDown(
        () => Process.runSync('kill', ['-9', left.readAsStringSync().trim()]),
      );
      final watch = Stopwatch()..start();

      final outcome = await SecondEngine(
        rules: ruleRegistry,
        dartExecutable: leaves.path,
        timeLimit: const Duration(seconds: 8),
      ).judge(project);

      expect(
        outcome,
        isA<SecondEngineResult>()
            .having((result) => result.violations, 'violations', isEmpty)
            .having((result) => result.compileErrors, 'errors', isEmpty),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 8)));
    }, testOn: '!windows');

    test(
      'and ends every process that program started, when the limit is '
      'reached: the standard analysis command starts an analysis server, '
      'which starts further processes, and none of them is left behind',
      () async {
        final root = await temporaryProject({'lib/a.dart': 'int one = 1;\n'});
        String pidFile(String name) => p.join(root, name);
        // A program that starts a child, which starts a child of its own,
        // and then waits for them: each says which process it is.
        final inner = File(p.join(root, 'server.sh'))
          ..writeAsStringSync(
            '#!/bin/sh\n'
            'echo \$\$ > "${pidFile('child')}"\n'
            'sleep 61 &\n'
            'echo \$! > "${pidFile('grandchild')}"\n'
            'wait\n',
          );
        final hangs = File(p.join(root, 'hangs.sh'))
          ..writeAsStringSync(
            '#!/bin/sh\n'
            'echo \$\$ > "${pidFile('started')}"\n'
            '"${inner.path}" &\n'
            'wait\n',
          );
        Process.runSync('chmod', ['+x', hangs.path, inner.path]);
        final project = Project(root);
        addTearDown(project.dispose);

        final outcome = await SecondEngine(
          rules: ruleRegistry,
          dartExecutable: hangs.path,
          timeLimit: const Duration(seconds: 2),
        ).judge(project);

        expect(
          outcome,
          isA<SecondEngineFailure>().having(
            (failure) => failure.reason,
            'reason',
            contains('did not end within 2 seconds'),
          ),
        );
        for (final name in ['started', 'child', 'grandchild']) {
          final process = File(pidFile(name)).readAsStringSync().trim();
          addTearDown(() => Process.runSync('kill', ['-9', process]));
          // The process is gone: no signal can be sent to it any more.
          var gone = false;
          for (var tries = 0; tries < 50 && !gone; tries++) {
            gone = Process.runSync('kill', ['-0', process]).exitCode != 0;
            if (!gone) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
          }
          expect(
            gone,
            isTrue,
            reason: 'The process $process, `$name`, still runs.',
          );
        }
      },
      testOn: '!windows',
    );

    test('of five minutes unless it is given another', () {
      expect(SecondEngine.defaultTimeLimit, const Duration(minutes: 5));
      expect(
        SecondEngine(rules: ruleRegistry).timeLimit,
        SecondEngine.defaultTimeLimit,
      );
    });
  });

  group('the second engine, started and then stopped before the standard '
      'analysis command has ended,', () {
    test('ends the program it started with every process that program '
        'started, and the call ends as one that could not be run', () async {
      final root = await temporaryProject({'lib/a.dart': 'int one = 1;\n'});
      String pidFile(String name) => p.join(root, name);
      final hangs = File(p.join(root, 'hangs.sh'))
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'sleep 62 &\n'
          'echo \$! > "${pidFile('child')}"\n'
          'echo \$\$ > "${pidFile('started')}"\n'
          'wait\n',
        );
      Process.runSync('chmod', ['+x', hangs.path]);
      final project = Project(root);
      addTearDown(project.dispose);

      final run = SecondEngine(
        rules: ruleRegistry,
        dartExecutable: hangs.path,
      ).start(project);
      for (var tries = 0; tries < 500; tries++) {
        if (File(pidFile('started')).existsSync() &&
            File(pidFile('started')).lengthSync() > 0) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await run.stop();
      final outcome = await run.outcome;

      expect(
        outcome,
        isA<SecondEngineFailure>().having(
          (failure) => failure.reason,
          'reason',
          'The standard analysis command was stopped before it ended.',
        ),
      );
      for (final name in ['started', 'child']) {
        final process = File(pidFile(name)).readAsStringSync().trim();
        addTearDown(() => Process.runSync('kill', ['-9', process]));
        var gone = false;
        for (var tries = 0; tries < 50 && !gone; tries++) {
          gone = Process.runSync('kill', ['-0', process]).exitCode != 0;
          if (!gone) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
        }
        expect(
          gone,
          isTrue,
          reason: 'The process $process, `$name`, still runs.',
        );
      }
    }, testOn: '!windows');

    test('does not wait for a runner that is given and never ends, and '
        'starts no further run', () async {
      final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
      var calls = 0;

      final run = SecondEngine(
        rules: ruleRegistry,
        run: (executable, arguments, {required workingDirectory}) {
          calls++;
          return Completer<ProgramRun>().future;
        },
      ).start(project);
      await Future<void>.delayed(Duration.zero);
      await run.stop().timeout(const Duration(seconds: 10));

      expect(await run.outcome, isA<SecondEngineFailure>());
      expect(calls, 1);
    });

    test('changes nothing where the command has ended', () async {
      final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
      final runs = RecordedRuns(stdout: reportOf(const []));

      final run = SecondEngine(
        rules: ruleRegistry,
        run: runs.run,
      ).start(project);
      final outcome = await run.outcome;
      await run.stop();

      expect(outcome, isA<SecondEngineResult>());
      expect(await run.outcome, same(outcome));
    });
  });

  group('the second engine, with a rule registry of its own,', () {
    test('takes the names to drop from that registry, whatever the severity '
        'of the diagnostic, and keeps a code the registry does not '
        'have', () async {
      final project = memoryProject({'lib/a.dart': 'int target() => 1;\n'});
      final file = project.absolutePath('lib/a.dart');
      final runs = RecordedRuns(
        stdout: reportOf([
          diagnostic(code: 'report_named_functions', file: file),
          diagnostic(
            code: 'report_int_variables',
            file: file,
            severity: 'ERROR',
          ),
          diagnostic(code: 'avoid_non_null_assertion', file: file),
        ]),
      );

      final result = await _judged(
        project,
        runs,
        rules: RuleRegistry(const [
          ReportNamedFunctions(),
          ReportIntVariables(),
        ]),
      );

      expect(result.compileErrors, isEmpty);
      expect(result.violations.map((violation) => violation.rule), [
        'avoid_non_null_assertion',
      ]);
    });
  });
}

/// How long the standard analysis command takes at the least in the tests
/// of the duration. A timer of the test waits 40 milliseconds; the margin is
/// for a clock that is coarser than the timer.
const _runTime = Duration(milliseconds: 30);

/// The failure the second engine returns for a project when the standard
/// analysis command gives [runs].
Future<SecondEngineFailure> _failed(RecordedRuns runs) async {
  final project = memoryProject({'lib/a.dart': 'int one = 1;\n'});
  final outcome = await SecondEngine(
    rules: ruleRegistry,
    run: runs.run,
  ).judge(project);
  return switch (outcome) {
    SecondEngineFailure() => outcome,
    SecondEngineResult() => fail(
      'The second engine returned a result with '
      '${outcome.compileErrors.length} compile errors and '
      '${outcome.violations.length} violations.',
    ),
  };
}

/// What the second engine returns for [project] when the standard analysis
/// command gives [runs].
Future<SecondEngineResult> _judged(
  Project project,
  RecordedRuns runs, {
  RuleRegistry? rules,
  List<String>? files,
}) async {
  final outcome = await SecondEngine(
    rules: rules ?? ruleRegistry,
    run: runs.run,
  ).judge(project, files: files);
  return switch (outcome) {
    SecondEngineResult() => outcome,
    SecondEngineFailure() => fail('The second engine failed: $outcome'),
  };
}
