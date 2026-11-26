/// The command `gate --scope changed` in a project that is in a git
/// repository, with assay's own engine for real and a standard analysis
/// command that is recorded: the changed files come from git, compared with
/// the commit of a mark or with the commit that is checked out. Each repository is a throwaway one in a temporary
/// directory outside the project.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/console_text.dart';
import '../support/gate_runs.dart';
import '../support/listed_change.dart';
import '../support/standard_analysis.dart';
import '../support/temporary_project.dart';
import '../support/throwaway_repository.dart';

const _report = '.dart_tool/assay/reports/gate-changed.txt';

const _changed = ['--scope', 'changed', '--reporter', 'json'];

/// The arguments of `gate` that judge the change of the project at [root]
/// since its mark, with the JSON reporter.
List<String> _sinceMark(String root) => [..._changed, ...changeOptions(root)];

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
    test('a file that differs from the commit of the mark and has a '
        'blocking violation fails the gate', () async {
      final repository = await _repository();
      final base = repository.currentCommit;
      // The mark is taken here, with what is checked out.
      await startChange(repository.root);
      final before = await runGate(
        repository.root,
        _sinceMark(repository.root),
      );
      repository.write('lib/changing.dart', assertion);

      final run = await runGate(repository.root, _sinceMark(repository.root));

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
        run.result?['notes'],
        contains(
          contains('compared with the commit ${_short(base)} of the mark'),
        ),
      );
    });

    test('git is asked once what differs from the commit of the mark, for the '
        'changed files and for the files the change took away alike', () async {
      final repository = await _repository({'lib/going.dart': 'int g = 0;\n'});
      await startChange(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..write('lib/added.dart', 'int added = 0;\n')
        ..delete('lib/going.dart');
      final log = p.join(temporaryDirectory(), 'git.log');

      final run = await runGate(
        repository.root,
        _sinceMark(repository.root),
        setup: RunSetup(git: loggedGit(log)),
      );

      expect(filesOf(run.result), [
        'lib/added.dart judged changed',
        'lib/changing.dart judged changed',
      ]);
      final calls = File(log).readAsLinesSync();
      int asked(String question) =>
          calls.where((call) => call.contains(question)).length;
      // What differs from the commit of the mark, the files git does not look
      // at, and the untracked files: each asked once in one run.
      expect(asked('diff'), 1, reason: calls.join('\n'));
      expect(asked('ls-files -z -v'), 1, reason: calls.join('\n'));
      expect(asked('--others --exclude-standard'), 1, reason: calls.join('\n'));
      // The whole of what one run asks: where the project is in its
      // repository, the three above with the content of the one file that
      // differs, the ignored Dart files and which of the shipped files git
      // ignores, here the pubspec alone, and the submodules. What the
      // options files were before the change is in the mark.
      expect(asked('--ignored'), 2, reason: calls.join('\n'));
      expect(calls, hasLength(8), reason: calls.join('\n'));
    }, testOn: '!windows');

    test('the same file passes once it is fixed', () async {
      final repository = await _repository();
      await startChange(repository.root);
      repository.write('lib/changing.dart', assertion);
      final failing = await runGate(
        repository.root,
        _sinceMark(repository.root),
      );
      repository.write(
        'lib/changing.dart',
        'int lengthOf(String? text) => text == null ? 0 : text.length;\n',
      );

      final run = await runGate(repository.root, _sinceMark(repository.root));

      expect(failing.exitCode, 1);
      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
      expect(violationsOf(run.result), isEmpty);
    });

    test('a file with a blocking violation that does not differ from the '
        'commit of the mark does not matter on a change', () async {
      final repository = await _repository();
      await startChange(repository.root);
      repository.write('lib/clean.dart', 'int one() => 1;\nint two() => 2;\n');

      final run = await runGate(repository.root, _sinceMark(repository.root));

      expect(run.exitCode, 0);
      expect(filesOf(run.result), ['lib/clean.dart judged changed']);
    });

    test('a new file that git does not track yet is a changed file', () async {
      final repository = await _repository();
      await startChange(repository.root);
      repository.write('lib/added.dart', assertion);

      final run = await runGate(repository.root, _sinceMark(repository.root));

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/added.dart judged changed']);
    });

    test('what the change committed after the mark was taken is still '
        'part of the change: the commit of the mark stays', () async {
      final repository = await _repository();
      await startChange(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..commit('The change is committed');

      final run = await runGate(repository.root, _sinceMark(repository.root));

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
    });

    test('what assay itself keeps under .dart_tool/, and any other file '
        'there, is not judged where the repository does not ignore that '
        'directory', () async {
      final repository = await _repository();
      await startChange(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..write('.dart_tool/build/generated.dart', assertion);
      final analysis = RecordedRuns(stdout: reportOf(const []));

      final run = await runGate(
        repository.root,
        _sinceMark(repository.root),
        setup: RunSetup(analysis: analysis),
      );

      expect(
        File(p.join(repository.root, listedChangeMark)).existsSync(),
        isTrue,
      );
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
      expect(analysis.calls.single.arguments, [
        'analyze',
        '--format=json',
        p.join(repository.root, 'lib', 'changing.dart'),
      ]);
    });

    test('and says so, with the commit of the mark, below the console report '
        'and in the full report', () async {
      final repository = await _repository({'.gitignore': '.dart_tool/\n'});
      final base = repository.currentCommit;
      await startChange(repository.root);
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
        ...changeOptions(repository.root),
      ]);

      expect(run.exitCode, 1);
      expect(
        unbroken(run.out),
        endsWith(
          'Changed files: from git, compared with the commit '
          '${_short(base)} of the mark at `$listedChangeMark`. $note'
          'Full report: $_report ',
        ),
      );
      expect(
        unbroken(fullReportOf(repository.root, _report)),
        contains(
          'Changed files: from git, compared with the commit '
          '${_short(base)} of the mark at `$listedChangeMark`. ${note}Timings: ',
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
      await startChange(repository.root);
      submodule.write('inner.dart', assertion);
      const note =
          'None changed. Changes in `lib/shared` were not judged because '
          'it is a separate repository. ';

      final run = await runGate(repository.root, [
        '--scope',
        'changed',
        ...changeOptions(repository.root),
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

  group('gate --scope changed, with no mark and no commit to judge the '
      'change since,', () {
    test('compares the working tree with the commit that is checked out, '
        'and says so', () async {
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
      expect(after.exitCode, 0);
      expect(
        unbroken(after.out),
        contains(
          'compared with the commit that is checked out, '
          '${_short(committed)}. ',
        ),
      );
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
      await startChange(root);
      final ofMark = await runGate(root, [
        '--scope',
        'changed',
        ...changeOptions(root),
      ]);

      expect(byHand.exitCode, 1);
      expect(
        unbroken(byHand.out),
        allOf(
          contains('assay gate * core * 11 rules * 2 changed files '),
          contains(
            'Changed files: from git, in a repository with no commit, so '
            'every file counts as changed. ',
          ),
        ),
      );
      expect(ofMark.exitCode, 1);
      expect(
        unbroken(ofMark.out),
        contains(
          'Changed files: from git, in a repository that had no commit when '
          'the mark at `$listedChangeMark` was taken, so every file counts '
          'as changed. ',
        ),
      );
    });
  });

  group('gate --scope changed, where a changed file was hidden from git '
      'since the mark was taken,', () {
    for (final (ignoreFile, where) in [
      ('.gitignore', 'the ignore file of the project'),
      ('.git/info/exclude', 'the ignore file of the repository itself'),
    ]) {
      test('still judges a new file that $where hides: the gate fails as '
          'it did before the file was hidden', () async {
        final repository = await _repository();
        await startChange(repository.root);
        repository.write('lib/added.dart', assertion);
        final before = await runGate(
          repository.root,
          _sinceMark(repository.root),
        );
        repository.write(ignoreFile, 'lib/added.dart\n');

        final run = await runGate(repository.root, _sinceMark(repository.root));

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
      await startChange(repository.root);
      repository
        ..write('lib/changing.dart', assertion)
        ..git(['update-index', '--assume-unchanged', 'lib/changing.dart']);

      final run = await runGate(repository.root, _sinceMark(repository.root));

      expect(run.exitCode, 1);
      expect(filesOf(run.result), ['lib/changing.dart judged changed']);
    });

    test('leaves out what git ignored already when the mark was first '
        'taken, written since or not, and what the configuration '
        'excludes: the full report counts neither', () async {
      final repository = await _repository({
        '.gitignore': '*.g.dart\nlib/generated/\n',
        'analysis_options.yaml':
            '${adoptsCore}assay:\n  exclude:\n    - lib/excluded/**\n',
        'lib/model.g.dart': assertion,
        'lib/generated/api.dart': assertion,
      });
      await startChange(repository.root);
      repository
        ..write('lib/model.g.dart', '$assertion// Generated again.\n')
        ..write('lib/excluded/hidden.dart', assertion)
        ..write('.git/info/exclude', 'lib/excluded/hidden.dart\n');

      final run = await runGate(repository.root, _sinceMark(repository.root));

      expect(run.exitCode, 0);
      expect(filesOf(run.result), isEmpty);
      expect(
        unbroken(fullReportOf(repository.root, _report)),
        isNot(contains('that the configuration excludes')),
      );
    });
  });

  group('gate --scope changed, when git does not say which files '
      'changed,', () {
    test('exits with 3: no answer of git is never taken for no changed '
        'files', () async {
      final repository = await _repository();
      await startChange(repository.root);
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
        _sinceMark(repository.root),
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

    test('exits with 3 where there is a `.git` and git gives no '
        'answer', () async {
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
        'has nothing to say about this project. Run `git status` in the '
        'project to see why.\n',
      );
    });
  });
}
