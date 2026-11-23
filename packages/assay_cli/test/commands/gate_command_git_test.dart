/// The command `gate --scope changed` in a project that is in a git
/// repository, with assay's own engine for real and a standard analysis
/// command that is recorded: the changed files come from git, compared with
/// the session base. Each repository is a throwaway one in a temporary
/// directory outside the project.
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

const List<String> _ofSession = [..._changed, '--session', _session];

/// A project in a throwaway repository, all of it committed: a blocking
/// violation of a rule of assay in `lib/untouched.dart` and none in
/// `lib/changing.dart` and `lib/clean.dart`, with [files] added or in place
/// of those.
///
/// The repository does not ignore `.dart_tool/`, so that what assay keeps
/// there is among the files git names as changed.
Future<ThrowawayRepository> _repository([
  Map<String, String> files = const {},
]) async {
  final root = await temporaryProject({
    ...publishablePackage,
    'analysis_options.yaml': adoptsCore,
    'lib/changing.dart': assertionFixed,
    'lib/untouched.dart': assertion,
    'lib/clean.dart': 'int one() => 1;\n',
    ...files,
  });
  return ThrowawayRepository.at(root)..commit();
}

/// The first twelve characters of [commit], as the gate names a commit.
String _short(String commit) => commit.substring(0, 12);

void main() {
  group('gate --scope changed, in a project in a repository, takes the '
      'changed files from git:', () {
    test('a file that differs from the session base and has a blocking '
        'violation fails the gate', () async {
      final repository = await _repository();
      final base = repository.currentCommit;
      // The session is first observed here, with what is checked out.
      observe(repository.root);
      final before = await runGate(repository.root, _ofSession);
      repository.write('lib/changing.dart', assertion);

      final run = await runGate(repository.root, _ofSession);

      expect(before.exitCode, 0);
      expect(filesOf(before.result), isEmpty);
      expect(run.exitCode, 1);
      expect(run.err, isEmpty);
      expect(run.result, containsPair('scope', 'changed'));
      expect(run.result, containsPair('failedBecause', ['blocking_violation']));
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/changing.dart:1:35',
      ]);
      expect(
        SessionObservation.of(
          SessionStore(repository.root).read(_session),
        )?.base,
        SessionBase.commit(base),
      );
    });

    test('git is asked once what differs from the session base, for the '
        'changed files and for the files the change took away alike', () async {
      final repository = await _repository({'lib/going.dart': 'int g = 0;\n'});
      observe(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..write('lib/added.dart', 'int added = 0;\n')
        ..delete('lib/going.dart');
      final log = p.join(temporaryDirectory(), 'git.log');

      final run = await runGate(
        repository.root,
        _ofSession,
        setup: RunSetup(git: loggedGit(log)),
      );

      expect(filesOf(run.result), [
        'lib/added.dart judged changed',
        'lib/changing.dart judged changed',
      ]);
      final calls = File(log).readAsLinesSync();
      int asked(String question) =>
          calls.where((call) => call.contains(question)).length;
      // What differs from the session base, the files git does not look
      // at, and the untracked files: each asked once in one run.
      expect(asked('diff'), 1, reason: calls.join('\n'));
      expect(asked('ls-files -z -v'), 1, reason: calls.join('\n'));
      expect(asked('--others --exclude-standard'), 1, reason: calls.join('\n'));
      // The whole of what one run asks: where the project is in its
      // repository, the three above with the content of the one file that
      // differs and the ignored Dart files, the submodules, and what the
      // options files were at the session base.
      expect(calls, hasLength(10), reason: calls.join('\n'));
    }, testOn: '!windows');

    test('the same file passes once it is fixed', () async {
      final repository = await _repository();
      observe(repository.root);
      repository.write('lib/changing.dart', assertion);
      final failing = await runGate(repository.root, _ofSession);
      repository.write(
        'lib/changing.dart',
        'int lengthOf(String? text) => text == null ? 0 : text.length;\n',
      );

      final run = await runGate(repository.root, _ofSession);

      expect(failing.exitCode, 1);
      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
      expect(violationsOf(run.result), isEmpty);
    });

    test('a file with a blocking violation that does not differ from the '
        'session base does not matter at turn end', () async {
      final repository = await _repository();
      observe(repository.root);
      repository.write('lib/clean.dart', 'int one() => 1;\nint two() => 2;\n');

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/clean.dart judged changed']);
    });

    test('a new file that git does not track yet is a changed file', () async {
      final repository = await _repository();
      observe(repository.root);
      repository.write('lib/added.dart', assertion);

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/added.dart judged changed']);
    });

    test('what the session committed after it was first observed is still '
        'part of the change: the session base stays', () async {
      final repository = await _repository();
      observe(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..commit('The agent commits during its turn');

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
    });

    test('what assay itself keeps under .dart_tool/, and any other file '
        'there, is not judged where the repository does not ignore that '
        'directory', () async {
      final repository = await _repository();
      observe(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..write('.dart_tool/build/generated.dart', assertion);
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(
        repository.root,
        _ofSession,
        setup: RunSetup(analysis: analysis),
      );

      expect(
        repository.git(['status', '--porcelain', '--untracked-files=all']),
        contains('.dart_tool/assay/sessions/'),
      );
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
      expect(analysis.calls.single.arguments, [
        'analyze',
        '--format=json',
        p.join(repository.root, 'lib', 'changing.dart'),
      ]);
    });

    test('and says so, with the session base, below the console report '
        'and in the full report', () async {
      final repository = await _repository({'.gitignore': '.dart_tool/\n'});
      final base = repository.currentCommit;
      observe(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..write('README.md', '# A project\n');
      const note =
          '1 changed file, 1 judged: the Dart files that the '
          'configuration does not exclude. The other files of the change: '
          '1 that is no Dart file. ';

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--session',
        _session,
      ]);

      expect(run.exitCode, 1);
      expect(
        unbroken(run.out),
        endsWith(
          'Changed files: from git, compared with the session base '
          '${_short(base)} of the session `abc123`. $note'
          'Full report: $_report ',
        ),
      );
      expect(
        unbroken(fullReportOf(repository.root, _report)),
        contains(
          'Changed files: from git, compared with the session base '
          '${_short(base)} of the session `abc123`. ${note}Timings: ',
        ),
      );
    });
  });

  group('gate --scope changed, where a submodule below the project holds '
      'a change,', () {
    test('judges nothing inside it, which changes no verdict, and says '
        'below the console report and in the full report that the changes '
        'in it were not judged because it is a separate '
        'repository', () async {
      final repository = await _repository({'.gitignore': '.dart_tool/\n'});
      final shared = p.join(repository.root, 'lib', 'shared');
      Directory(shared).createSync();
      final submodule = ThrowawayRepository.at(shared)
        ..write('inner.dart', assertionFixed)
        ..commit();
      repository
        ..git(['add', 'lib/shared'])
        ..commit('With a submodule');
      observeSession(
        projectRoot: repository.root,
        session: _session,
        by: SessionObserver.sessionStart,
        means: ObservationMeans(
          configurationMark: markOf(repository.root),
          now: () => theDayOfTheGate,
          git: hermeticGit,
        ),
      );
      submodule.write('inner.dart', assertion);
      const note =
          'None changed. Changes in `lib/shared` were not judged because '
          'it is a separate repository. ';

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        '--session',
        _session,
      ]);

      expect(run.exitCode, 0);
      expect(run.err, isEmpty);
      expect(unbroken(run.out), contains('${note}Full report: $_report '));
      expect(
        unbroken(fullReportOf(repository.root, _report)),
        contains('${note}Timings: '),
      );
    });
  });

  group('gate --scope changed, run by hand in a repository in which no '
      'session was observed,', () {
    test('compares the working tree with the commit that is checked out, '
        'says so, and keeps nothing for a session', () async {
      final repository = await _repository();
      repository.write('lib/changing.dart', assertion);

      final run = await runGate(repository.root, ['--scope', 'changed']);
      final judged = await runGate(repository.root, _changed);
      final committed = repository.commit('By hand');
      final after = await runGate(repository.root, ['--scope', 'changed']);

      expect(run.exitCode, 1);
      expect(filesOf(judged.result), ['lib/changing.dart judged changed']);
      expect(
        judged.result,
        containsPair('report', {
          'path': '.dart_tool/assay/reports/gate-changed.txt',
        }),
      );
      expect(
        unbroken(run.out),
        contains(
          'Changed files: from git, compared with the commit that is '
          'checked out, ',
        ),
      );
      expect(unbroken(run.out), contains(', as no session is known. '));
      expect(after.exitCode, 0);
      expect(
        unbroken(after.out),
        contains(
          'compared with the commit that is checked out, '
          '${_short(committed)}, as no session is known. ',
        ),
      );
      expect(SessionStore(repository.root).sessions(), isEmpty);
    });
  });

  group('gate --scope changed, in a repository with no commit yet,', () {
    test('judges every file of the project, since nothing existed before, '
        'and says so', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
        'lib/untouched.dart': assertion,
        'lib/clean.dart': 'int one() => 1;\n',
      });
      ThrowawayRepository.at(root);

      final byHand = await runGate(root, ['--scope', 'changed']);
      observe(root);
      final ofSession = await runGate(root, [
        '--scope',
        'changed',
        '--session',
        _session,
      ]);

      expect(byHand.exitCode, 1);
      expect(
        unbroken(byHand.out),
        allOf(
          contains('assay gate * core * 11 rules * 2 changed files '),
          contains(
            'Changed files: from git, in a repository with no commit, so '
            'every file counts as changed, as no session is known. ',
          ),
        ),
      );
      expect(ofSession.exitCode, 1);
      expect(
        unbroken(ofSession.out),
        contains(
          'Changed files: from git, in a repository that had no commit when '
          'the session `abc123` was first observed, so every file counts as '
          'changed. ',
        ),
      );
    });
  });

  group('gate --scope changed, where a changed file was hidden from git '
      'since the session was first observed,', () {
    for (final (ignoreFile, where) in [
      ('.gitignore', 'the ignore file of the project'),
      ('.git/info/exclude', 'the ignore file of the repository itself'),
    ]) {
      test('still judges a new file that $where hides: the gate fails as '
          'it did before the file was hidden', () async {
        final repository = await _repository();
        observe(repository.root);
        repository.write('lib/added.dart', assertion);
        final before = await runGate(repository.root, _ofSession);
        repository.write(ignoreFile, 'lib/added.dart\n');

        final run = await runGate(repository.root, _ofSession);

        expect(before.exitCode, 1);
        expect(run.exitCode, 1);
        expect(filesOf(run.result), ['lib/added.dart judged changed']);
        expect(violationsOf(run.result), [
          'blocking assay avoid_non_null_assertion lib/added.dart:1:35',
        ]);
      });
    }

    test('still judges a tracked file whose entry of the index is marked '
        'as unchanged', () async {
      final repository = await _repository();
      observe(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..git(['update-index', '--assume-unchanged', 'lib/changing.dart']);

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
    });

    test('leaves out what git ignored already when the session was first '
        'observed, written since or not, and what the configuration '
        'excludes: the full report counts neither', () async {
      final repository = await _repository({
        '.gitignore': '*.g.dart\nlib/generated/\n',
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  exclude:\n    - lib/excluded/**\n',
        'lib/model.g.dart': assertion,
        'lib/generated/api.dart': assertion,
      });
      observe(repository.root);
      repository
        ..write('lib/model.g.dart', '$assertion// Generated again.\n')
        ..write('lib/excluded/hidden.dart', assertion)
        ..write('.git/info/exclude', 'lib/excluded/hidden.dart\n');

      final run = await runGate(repository.root, _ofSession);

      expect(run.exitCode, 0);
      expect(filesOf(run.result), isEmpty);
      expect(
        unbroken(fullReportOf(repository.root, _report)),
        isNot(contains('that the configuration excludes')),
      );
    });
  });

  group('gate --scope changed, for a session that was first observed when '
      'the project was in no repository,', () {
    test('still takes the changed files from the session ledger once the '
        'project is a repository and everything is committed: the commit '
        'that is checked out is never what such a session is compared '
        'with, and the person is warned', () async {
      final root = await temporaryProject({
        ...publishablePackage,
        'analysis_options.yaml': adoptsCore,
        'lib/clean.dart': 'int one() => 1;\n',
      });
      writeFile(root, 'lib/added.dart', assertion);
      recordFileTouch(
        projectRoot: root,
        touch: FileTouch(
          session: _session,
          file: p.join(root, 'lib', 'added.dart'),
          change: const FileWritten(existedBefore: false),
        ),
        means: ObservationMeans(
          configurationMark: markOf(root),
          now: () => theDayOfTheGate,
          git: hermeticGit,
        ),
      );
      final before = await runGate(root, _ofSession);
      ThrowawayRepository.at(root).commit('Everything, the violation too');

      final run = await runGate(root, _ofSession);
      final hook = await runGate(root, [
        '--agent',
        'claude-code',
      ], input: claudeCodeTurnEndInput());

      expect(before.exitCode, 1);
      expect(before.err, isEmpty);
      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/added.dart judged changed']);
      expect(violationsOf(run.result), [
        'blocking assay avoid_non_null_assertion lib/added.dart:1:35',
      ]);
      expect(
        run.err,
        'warning: the session `abc123` was first observed when git had '
        'nothing to say about this project, so its changed files are still '
        'taken from the session ledger of the session `abc123`, which does '
        'not see a file that a shell command wrote. A session that starts '
        'now is compared with git.\n',
      );
      expect(
        unbroken(fullReportOf(root, _report)),
        contains(
          'Changed files: from the session ledger of the session `abc123`, '
          'as git had nothing to say about the project when the session '
          'was first observed. 1 changed file, 1 judged: ',
        ),
      );
      expect(hook.result, containsPair('decision', 'block'));
    });
  });

  group('gate --scope changed, when git does not say which files '
      'changed,', () {
    test('exits with 3: no answer of git is never taken for no changed '
        'files', () async {
      final repository = await _repository();
      observe(repository.root);
      repository.write('lib/changing.dart', assertion);
      // A git that knows the repository and fails when asked what differs.
      final failing = File(p.join(temporaryDirectory(), 'git.sh'))
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'case "\$1" in\n'
          '  diff-index|ls-files) echo "fatal: the index is broken" >&2; '
          'exit 128;;\n'
          'esac\n'
          'exec git "\$@"\n',
        );
      Process.runSync('chmod', ['+x', failing.path]);

      final run = await runGate(
        repository.root,
        _ofSession,
        setup: RunSetup(
          git: GitProgram(
            executable: failing.path,
            environment: hermeticEnvironment,
          ),
        ),
      );

      expect(run.exitCode, 3);
      expect(run.out, isEmpty);
      expect(
        run.err,
        allOf(
          startsWith(
            'assay could not run: The changed files cannot be read from '
            'git: ',
          ),
          contains('fatal: the index is broken'),
        ),
      );
    }, testOn: '!windows');

    test('falls back to the session ledger where there is a `.git` and '
        'git has given no answer about the project since the session was '
        'first observed, and says so plainly: on '
        'standard error, below the console report and in the full '
        'report', () async {
      final repository = await _repository();
      repository.write('lib/changing.dart', assertion);
      recordFileTouch(
        projectRoot: repository.root,
        touch: FileTouch(
          session: _session,
          file: p.join(repository.root, 'lib', 'changing.dart'),
          change: const FileWritten(existedBefore: true),
        ),
        means: ObservationMeans(
          configurationMark: markOf(repository.root),
          now: () => theDayOfTheGate,
          git: const GitProgram(executable: 'no-such-git-program'),
        ),
      );
      final where = p.join(repository.root, '.git');

      final run = await runGate(
        repository.root,
        ['--scope', 'changed', '--session', _session],
        setup: const RunSetup(
          git: GitProgram(executable: 'no-such-git-program'),
        ),
      );

      expect(run.exitCode, 1);
      expect(
        run.err,
        'warning: there is a `.git` at `$where`, but git has nothing to say '
        'about this project, so the changed files are taken from the '
        'session ledger of the session `abc123`, which does not see a file '
        'that a shell command wrote. Run `git status` in the project to '
        'see why.\n',
      );
      const note =
          'Changed files: from the session ledger of the session `abc123`, '
          'as git has nothing to say about the project although there is a '
          '`.git` at ';
      expect(unbroken(run.out), contains(note));
      expect(unbroken(fullReportOf(repository.root, _report)), contains(note));
      expect(
        unbroken(run.out),
        contains('assay gate * core * 11 rules * 1 changed file '),
      );
    });

    test('could not run, and does not fall back to the session ledger, '
        'where the session has a session base and git no longer answers: '
        'the turn-end hook does not pass by a ledger that holds less than '
        'git knew, and shows the person that nothing was judged', () async {
      final repository = await _repository();
      final base = repository.currentCommit;
      // Git answers: the session gets its session base, and the ledger a
      // file with nothing in it that fails.
      recordFileTouch(
        projectRoot: repository.root,
        touch: FileTouch(
          session: _session,
          file: p.join(repository.root, 'lib', 'clean.dart'),
          change: const FileWritten(existedBefore: true),
        ),
        means: ObservationMeans(
          configurationMark: markOf(repository.root),
          now: () => theDayOfTheGate,
          git: hermeticGit,
        ),
      );
      // A violation the ledger does not see, and git would.
      repository.write('lib/changing.dart', assertion);
      const noGit = GitProgram(executable: 'no-such-git-program');

      final hook = await runGate(
        repository.root,
        ['--agent', 'claude-code'],
        input: claudeCodeTurnEndInput(),
        setup: const RunSetup(git: noGit),
      );
      final byHand = await runGate(
        repository.root,
        _ofSession,
        setup: const RunSetup(git: noGit),
      );

      final error =
          'The changed files cannot be read from git: '
          'the session `abc123` has the session base ${_short(base)}, which '
          'git gave when the session was first observed, and git has '
          'nothing to say about this project now, although there is a '
          '`.git` at `${p.join(repository.root, '.git')}`. The session '
          'ledger does not stand in for it: it does not see a file that a '
          'shell command wrote. Run `git status` in the project to see '
          'why.';
      expect(hook.exitCode, 0);
      expect(hook.result, {
        'systemMessage':
            'assay gate: COULD NOT RUN - $error\n'
            'The change of this turn was not judged.\n'
            'Next: run `assay gate --scope changed --session abc123` in the '
            'project to judge the change by hand.',
      });
      expect(byHand.exitCode, 3);
      expect(byHand.out, isEmpty);
      expect(byHand.err, 'assay could not run: $error\n');
    });

    test('exits with 3 where there is a `.git`, git gives no answer and '
        'no session is known whose session ledger could say '
        'instead', () async {
      final repository = await _repository();
      repository.write('lib/changing.dart', assertion);

      final run = await runGate(
        repository.root,
        _changed,
        setup: const RunSetup(
          git: GitProgram(executable: 'no-such-git-program'),
        ),
      );

      expect(run.exitCode, 3);
      expect(run.out, isEmpty);
      expect(
        run.err,
        'assay could not run: The changed files cannot be read from git: '
        'there is a `.git` at `${p.join(repository.root, '.git')}`, but git '
        'has nothing to say about this project, and no session is known '
        'whose session ledger could say instead. Run `git status` in the '
        'project to see why.\n',
      );
    });
  });
}
