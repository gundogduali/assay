import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/throwaway_repository.dart';

/// The source of changed files of the project at [root], from git, for a
/// change since [base].
GitChangedFiles _sourceOf(String root, {ChangeBase? base}) {
  final source = GitChangedFiles.of(root, base: base, git: hermeticGit);
  if (source == null) fail('`$root` is taken to be in no repository.');
  return source;
}

/// Every file below [root], those of the repository itself among them: by
/// its path, what it holds and when it was last written.
Map<String, String> _everythingIn(String root) => {
  for (final entity in Directory(
    root,
  ).listSync(recursive: true)..sort((a, b) => a.path.compareTo(b.path)))
    if (entity is File)
      p.relative(entity.path, from: root):
          '${entity.lastModifiedSync().toIso8601String()} '
          '${base64.encode(entity.readAsBytesSync())}',
};

void main() {
  group('the changed files from git', () {
    test('are the files that differ from the commit of the mark', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/modified.dart', 'int before = 1;\n')
        ..write('lib/untouched.dart', 'int same = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository.write('lib/modified.dart', 'int after = 2;\n');

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), ['lib/modified.dart']);
    });

    test('count a file that a commit after the commit of the mark changed', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/committed.dart', 'int before = 1;\n')
        ..write('lib/untouched.dart', 'int same = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/committed.dart', 'int after = 2;\n')
        ..write('lib/added.dart', 'int added = 3;\n')
        ..commit('A commit of the change');

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), ['lib/added.dart', 'lib/committed.dart']);
    });

    test('have the untracked files that git does not ignore among them, '
        'and none that it ignores', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', '*.log\nbuild/\n')
        ..write('lib/untouched.dart', 'int same = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/new.dart', 'int created = 1;\n')
        ..write('test/deep/new_test.dart', 'void main() {}\n')
        ..write('run.log', 'ignored\n')
        ..write('build/generated.dart', 'int ignored = 1;\n');

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), [
        'lib/new.dart',
        'test/deep/new_test.dart',
      ]);
    });

    test('have a file among them that git was told of and holds no '
        'content of yet', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/untouched.dart', 'int same = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/announced.dart', 'int created = 1;\n')
        ..git(['add', '--intent-to-add', 'lib/announced.dart'])
        ..write('lib/staged.dart', 'int created = 2;\n')
        ..git(['add', 'lib/staged.dart']);

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), ['lib/announced.dart', 'lib/staged.dart']);
      expect(source.beforeStateOf('lib/announced.dart'), const NoBeforeState());
    });

    test('do not have a file among them that the change deleted: those '
        'that were there at the commit of the mark are named apart', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/deleted.dart', 'int gone = 1;\n')
        ..write('lib/deleted_and_committed.dart', 'int gone = 2;\n')
        ..write('lib/modified.dart', 'int before = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..delete('lib/deleted_and_committed.dart')
        ..commit('A commit of the change')
        ..delete('lib/deleted.dart')
        ..write('lib/modified.dart', 'int after = 2;\n')
        ..write('lib/created_and_deleted.dart', 'int short = 1;\n')
        ..delete('lib/created_and_deleted.dart');

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), ['lib/modified.dart']);
      expect(source.deletedFiles(), [
        'lib/deleted.dart',
        'lib/deleted_and_committed.dart',
      ]);
    });

    test('do not count as deleted what is new and no file: a link to a '
        'directory and a repository nested in the project were never '
        'files, and a file in whose place there is a directory now was '
        'one', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/untouched.dart', 'int same = 1;\n')
        ..write('lib/replaced.dart', 'int gone = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('vendor/nested/file.txt', 'In a repository of its own\n')
        ..git(['init', '--quiet'], directory: 'vendor/nested')
        ..delete('lib/replaced.dart')
        ..write('lib/replaced.dart/inside.dart', 'int inside = 1;\n');
      Link(p.join(repository.root, 'linked')).createSync('lib');
      Link(p.join(repository.root, 'dangling')).createSync('nowhere');

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), ['lib/replaced.dart/inside.dart']);
      expect(source.deletedFiles(), ['lib/replaced.dart']);
    }, testOn: '!windows');

    test('do not have a file among them that was written again as it '
        'was, or that only became executable', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/rewritten.dart', 'int same = 1;\n')
        ..write('lib/executable.dart', 'int same = 3;\n')
        ..write('lib/back_again.dart', 'int same = 2;\n');
      final base = ChangeBase.commit(repository.commit());
      // The file is as it was, and git's record of when it was last
      // written no longer holds.
      repository
        ..write('lib/back_again.dart', 'int different = 3;\n')
        ..commit('A commit of the change')
        ..write('lib/back_again.dart', 'int same = 2;\n')
        ..delete('lib/rewritten.dart')
        ..write('lib/rewritten.dart', 'int same = 1;\n');
      File(
        p.join(repository.root, 'lib', 'rewritten.dart'),
      ).setLastModifiedSync(DateTime.now().add(const Duration(hours: 1)));
      if (!Platform.isWindows) {
        final file = p.join(repository.root, 'lib', 'executable.dart');
        expect(Process.runSync('chmod', ['+x', file]).exitCode, 0);
      }

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), isEmpty);
    });

    test('are named from the project root, and are the files of the '
        'project only, where the repository begins above the project', () {
      final repository = ThrowawayRepository.create()
        ..write('README.md', 'before\n')
        ..write('app/lib/modified.dart', 'int before = 1;\n')
        ..write('other/lib/modified.dart', 'int before = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('README.md', 'after\n')
        ..write('app/lib/modified.dart', 'int after = 2;\n')
        ..write('app/lib/new.dart', 'int created = 1;\n')
        ..write('other/lib/modified.dart', 'int after = 2;\n')
        ..write('other/lib/new.dart', 'int created = 1;\n');

      final source = _sourceOf(p.join(repository.root, 'app'), base: base);

      expect(source.changedFiles(), ['lib/modified.dart', 'lib/new.dart']);
    });
  });

  group('the changed files from git, of a mark whose ignored files are '
      'known,', () {
    /// The source for a mark taken now in [repository], with
    /// what git ignores at this moment as its ignored files.
    GitChangedFiles observedNow(
      ThrowawayRepository repository, {
      bool Function(String file)? isSource,
    }) {
      final base = ChangeBase.commit(repository.currentCommit);
      final then = IgnoredFiles(
        _sourceOf(
          repository.root,
          base: base,
        ).ignoredDartFiles(isSource: isSource),
      );
      final source = GitChangedFiles.of(
        repository.root,
        base: base,
        git: hermeticGit,
        standing: StandingIgnores(then, isSource: isSource ?? (_) => true),
      );
      return source ?? fail('`${repository.root}` is in no repository.');
    }

    test('have a Dart file among them that an ignore file hides since the '
        'mark was taken, whichever ignore file it is', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', 'build/\n')
        ..write('lib/untouched.dart', 'int same = 1;\n')
        ..commit();
      final source = observedNow(repository);
      repository
        ..write('lib/by_the_project.dart', 'int hidden = 1;\n')
        ..write('lib/by_the_person.dart', 'int hidden = 2;\n')
        ..write('lib/nested/by_a_directory.dart', 'int hidden = 3;\n')
        ..write('lib/nested/.gitignore', 'by_a_directory.dart\n')
        ..write('notes.txt', 'hidden, and no Dart file\n')
        ..write('.gitignore', 'build/\nlib/by_the_project.dart\nnotes.txt\n')
        ..write('.git/info/exclude', 'lib/by_the_person.dart\n');

      expect(source.changedFiles(), [
        '.gitignore',
        'lib/by_the_person.dart',
        'lib/by_the_project.dart',
        'lib/nested/.gitignore',
        'lib/nested/by_a_directory.dart',
      ]);
      expect(
        source.beforeStateOf('lib/by_the_person.dart'),
        const NoBeforeState(),
      );
    });

    test('do not have a file among them that git ignored already when the '
        'mark was taken, also when it was written since: the '
        'ignores of the project keep working', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', 'build/\n*.g.dart\n')
        ..write('lib/model.dart', 'int same = 1;\n')
        ..write('lib/model.g.dart', 'int generated = 1;\n')
        ..write('build/output.dart', 'int built = 1;\n')
        ..commit();
      final source = observedNow(repository);
      repository
        ..write('lib/model.g.dart', 'int generated = 2;\n')
        ..write('build/output.dart', 'int built = 2;\n');

      expect(source.changedFiles(), isEmpty);
      expect(source.deletedFiles(), isEmpty);
    });

    test('have a file among them that was ignored when the mark was '
        'first taken and is tracked or untracked now', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', '*.g.dart\n')
        ..write('lib/model.g.dart', 'int generated = 1;\n')
        ..write('lib/other.g.dart', 'int generated = 2;\n')
        ..commit();
      final source = observedNow(repository);
      repository
        ..write('.gitignore', 'lib/other.g.dart\n')
        ..write('lib/model.g.dart', 'int generated = 3;\n');

      expect(source.changedFiles(), ['.gitignore', 'lib/model.g.dart']);
    });

    test('keep and look for the files that are source of the project '
        'only: a file elsewhere that git ignores is none of them', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', '.dart_tool/\n*.g.dart\n')
        ..write('lib/model.g.dart', 'int generated = 1;\n')
        ..write('.dart_tool/build/entrypoint.dart', 'void main() {}\n')
        ..commit();
      bool isSource(String file) =>
          !file.startsWith('.dart_tool/') && !file.endsWith('.g.dart');

      final source = observedNow(repository, isSource: isSource);
      repository
        ..write('.dart_tool/build/other.dart', 'void main() {}\n')
        ..write('lib/other.g.dart', 'int generated = 2;\n')
        ..write('lib/hidden.dart', 'int hidden = 1;\n')
        ..write('.git/info/exclude', 'lib/hidden.dart\n');

      expect(_sourceOf(repository.root).ignoredDartFiles(isSource: isSource), [
        'lib/hidden.dart',
      ]);
      expect(source.changedFiles(), ['lib/hidden.dart']);
    });

    test('are named from the project root where the project is below the '
        'root of the repository', () {
      final repository = ThrowawayRepository.create()
        ..write('app/lib/untouched.dart', 'int same = 1;\n')
        ..write('other/lib/elsewhere.dart', 'int same = 2;\n');
      final base = ChangeBase.commit(repository.commit());
      final root = p.join(repository.root, 'app');
      GitChangedFiles sourceWith(IgnoredFiles then) =>
          GitChangedFiles.of(
            root,
            base: base,
            git: hermeticGit,
            standing: StandingIgnores(then, isSource: (_) => true),
          ) ??
          fail('`$root` is in no repository.');
      repository
        ..write('app/lib/hidden.dart', 'int hidden = 1;\n')
        ..write('other/lib/hidden.dart', 'int hidden = 2;\n')
        ..write('.git/info/exclude', 'hidden.dart\n');

      expect(sourceWith(IgnoredFiles(const [])).changedFiles(), [
        'lib/hidden.dart',
      ]);
      expect(
        sourceWith(IgnoredFiles(const ['lib/hidden.dart'])).changedFiles(),
        isEmpty,
      );
    });

    test('have a file among them whose entry of the index is marked so '
        'that git does not look at it, when its content differs from the '
        'commit of the mark, and not when it is as it was', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/assumed.dart', 'int before = 1;\n')
        ..write('lib/skipped.dart', 'int before = 2;\n')
        ..write('lib/assumed_and_same.dart', 'int same = 3;\n')
        ..write('lib/skipped_and_gone.dart', 'int same = 4;\n')
        ..write('lib/untouched.dart', 'int same = 5;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/assumed.dart', 'int after = 1;\n')
        ..write('lib/skipped.dart', 'int after = 2;\n')
        ..write('lib/staged.dart', 'int added = 6;\n')
        ..git(['add', 'lib/staged.dart'])
        ..write('lib/staged.dart', 'int added = 7;\n')
        ..git([
          'update-index',
          '--assume-unchanged',
          'lib/assumed.dart',
          'lib/assumed_and_same.dart',
          'lib/staged.dart',
        ])
        ..git([
          'update-index',
          '--skip-worktree',
          'lib/skipped.dart',
          'lib/skipped_and_gone.dart',
        ])
        ..delete('lib/skipped_and_gone.dart');

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), [
        'lib/assumed.dart',
        'lib/skipped.dart',
        'lib/staged.dart',
      ]);
      // A checkout of a part of the repository marks the files it leaves
      // out in this way, and none of them was deleted.
      expect(source.deletedFiles(), isEmpty);
    });

    test('still do not have a marked file among them that a commit of the '
        'change changed and that is written back as it was', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/back_again.dart', 'int same = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/back_again.dart', 'int different = 2;\n')
        ..commit('A commit of the change')
        ..git(['update-index', '--assume-unchanged', 'lib/back_again.dart'])
        ..write('lib/back_again.dart', 'int same = 1;\n');

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), isEmpty);
    });
  });

  group('the source of changed files from git', () {
    test('is there for a project in a repository, and not for a directory '
        'in none: the caller is given a list of the changes', () {
      final repository = ThrowawayRepository.create()..commit();
      final noRepository = temporaryDirectory();
      writeFile(noRepository, 'lib/a.dart', 'int a = 1;\n');

      expect(GitChangedFiles.of(repository.root, git: hermeticGit), isNotNull);
      expect(GitChangedFiles.of(noRepository, git: hermeticGit), isNull);
      expect(
        GitChangedFiles.of(p.join(noRepository, 'missing'), git: hermeticGit),
        isNull,
      );
    });

    test('is not there when git cannot be run', () {
      final repository = ThrowawayRepository.create()..commit();

      final source = GitChangedFiles.of(
        repository.root,
        git: GitProgram(
          executable: 'a-program-that-is-not-installed',
          environment: hermeticEnvironment,
        ),
      );

      expect(source, isNull);
    });

    test('is not there for a project that the repository above it '
        'ignores: git says nothing about its files', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', 'scratch/\n')
        ..write('scratch/app/lib/a.dart', 'int a = 1;\n')
        ..write('app/lib/a.dart', 'int a = 1;\n')
        ..commit();
      String project(String path) => p.join(repository.root, path);

      expect(
        GitChangedFiles.of(project('scratch/app'), git: hermeticGit),
        isNull,
      );
      expect(GitChangedFiles.of(project('app'), git: hermeticGit), isNotNull);
    });

    test('goes by the directory of the project, whatever repository the '
        'environment names', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int before = 1;\n')
        ..commit()
        ..write('lib/a.dart', 'int after = 2;\n');
      final other = ThrowawayRepository.create()
        ..write('lib/other.dart', 'int before = 1;\n')
        ..commit()
        ..write('lib/other.dart', 'int after = 2;\n');
      final noRepository = temporaryDirectory();
      // What git sets for a program that it starts itself, such as a git
      // hook.
      final named = GitProgram(
        environment: {
          ...hermeticEnvironment,
          'GIT_DIR': p.join(other.root, '.git'),
          'GIT_WORK_TREE': other.root,
          'GIT_INDEX_FILE': p.join(other.root, '.git', 'index'),
          'GIT_PREFIX': 'lib/',
        },
      );

      expect(GitChangedFiles.of(repository.root, git: named)?.changedFiles(), [
        'lib/a.dart',
      ]);
      expect(GitChangedFiles.of(noRepository, git: named), isNull);
    });

    test('fails, and does not answer with no changed files, when git '
        'does not have the commit of the mark', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int before = 1;\n')
        ..commit()
        ..write('lib/a.dart', 'int after = 2;\n');
      const unknown = ChangeBase.commit(
        '0123456789abcdef0123456789abcdef01234567',
      );

      final source = _sourceOf(repository.root, base: unknown);

      final failure = throwsA(
        isA<GitFailure>().having(
          (failure) => failure.message,
          'message',
          allOf(contains(unknown.commit), contains(repository.root)),
        ),
      );
      expect(source.changedFiles, failure);
      expect(() => source.beforeStateOf('lib/a.dart'), failure);
      expect(source.baselineBefore, failure);
    });

    test('only reads: the repository and the working tree are as they '
        'were, byte for byte', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', '*.log\n')
        ..write('assay_baseline.json', '{"schema": "assay.baseline/1"}\n')
        ..write('lib/modified.dart', 'int before = 1;\n')
        ..write('lib/staged.dart', 'int before = 1;\n')
        ..write('lib/rewritten.dart', 'int same = 1;\n')
        ..write('lib/deleted.dart', 'int gone = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/committed.dart', 'int created = 1;\n')
        ..commit('A commit of the change')
        ..write('lib/modified.dart', 'int after = 2;\n')
        ..write('lib/staged.dart', 'int after = 2;\n')
        ..git(['add', 'lib/staged.dart'])
        ..write('lib/untracked.dart', 'int created = 2;\n')
        ..write('run.log', 'ignored\n')
        ..delete('lib/deleted.dart')
        // As it was, at another time: git would bring its index up to date
        // for this file if it were asked the everyday way.
        ..write('lib/rewritten.dart', 'int same = 1;\n');
      File(
        p.join(repository.root, 'lib', 'rewritten.dart'),
      ).setLastModifiedSync(DateTime.now().add(const Duration(hours: 1)));
      final before = _everythingIn(repository.root);

      final source = _sourceOf(repository.root, base: base);
      final changed = source.changedFiles();
      [
        ...changed,
        'lib/deleted.dart',
        'lib/never.dart',
      ].forEach(source.beforeStateOf);
      source.baselineBefore();
      _sourceOf(repository.root).changedFiles();

      expect(changed, [
        'lib/committed.dart',
        'lib/modified.dart',
        'lib/staged.dart',
        'lib/untracked.dart',
      ]);
      final after = _everythingIn(repository.root);
      expect(after.keys, before.keys);
      for (final MapEntry(key: path, value: stamp) in before.entries) {
        expect(after[path], stamp, reason: 'the file `$path`');
      }
    });

    test('is there in a linked working tree with no branch checked out, '
        'and names the changed files of that working tree only', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int before = 1;\n');
      final checkedOut = repository.commit();
      final linked = temporaryDirectory();
      repository
        ..git(['worktree', 'add', '--quiet', '--detach', linked])
        ..write('lib/a.dart', 'int elsewhere = 3;\n');
      writeFile(linked, 'lib/new.dart', 'int created = 1;\n');

      final source = _sourceOf(linked);

      expect(source.base, ChangeBase.commit(checkedOut));
      expect(source.changedFiles(), ['lib/new.dart']);
      expect(
        source.beforeStateOf('lib/a.dart'),
        const BeforeText('int before = 1;\n'),
      );
    });

    test('compares with the current commit for a change with no recorded '
        'commit of the mark', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/committed.dart', 'int before = 1;\n')
        ..write('lib/modified.dart', 'int before = 1;\n')
        ..commit()
        ..write('lib/committed.dart', 'int after = 2;\n');
      final current = repository.commit('The current commit');
      repository.write('lib/modified.dart', 'int after = 2;\n');

      final source = _sourceOf(repository.root);

      expect(source.base, ChangeBase.commit(current));
      expect(source.changedFiles(), ['lib/modified.dart']);
    });

    test('takes every file for changed in a repository that has no commit '
        'yet', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', '*.log\n')
        ..write('lib/staged.dart', 'int staged = 1;\n')
        ..git(['add', 'lib/staged.dart'])
        ..write('lib/untracked.dart', 'int untracked = 1;\n')
        ..write('lib/staged_and_deleted.dart', 'int gone = 1;\n')
        ..git(['add', 'lib/staged_and_deleted.dart'])
        ..delete('lib/staged_and_deleted.dart')
        ..write('run.log', 'ignored\n');

      final source = _sourceOf(repository.root);

      expect(source.base, const ChangeBase.noCommit());
      expect(source.changedFiles(), [
        '.gitignore',
        'lib/staged.dart',
        'lib/untracked.dart',
      ]);
    });

    test('still takes every file for changed when the commit of the mark is a '
        'repository with no commit and the change has committed since', () {
      final repository = ThrowawayRepository.create();
      final base = _sourceOf(repository.root).base;
      repository
        ..write('lib/committed.dart', 'int committed = 1;\n')
        ..commit('A commit of the change')
        ..write('lib/untracked.dart', 'int untracked = 1;\n');

      final source = _sourceOf(repository.root, base: base);

      expect(source.changedFiles(), [
        'lib/committed.dart',
        'lib/untracked.dart',
      ]);
    });
  });

  group('the before-state of an options file from git', () {
    test(
      'is the file at the commit of the mark for a file of the project, also '
      'when a commit has changed it since, and none for one that was not '
      'there',
      () {
        final repository = ThrowawayRepository.create()
          ..write('analysis_options.yaml', 'include: shared.yaml\n');
        final base = ChangeBase.commit(repository.commit());
        repository
          ..write('analysis_options.yaml', 'assay:\n  exclude: []\n')
          ..write('shared.yaml', 'assay:\n  exclude: []\n')
          ..commit('A commit of the change')
          ..write('analysis_options.yaml', 'assay:\n  exclude: [lib/**]\n');
        Uri addressOf(String file) => p.toUri(p.join(repository.root, file));

        final source = _sourceOf(repository.root, base: base);

        expect(
          source.optionsFileBefore(
            addressOf('analysis_options.yaml'),
            file: 'analysis_options.yaml',
          ),
          const BeforeText('include: shared.yaml\n'),
        );
        expect(
          source.optionsFileBefore(
            addressOf('shared.yaml'),
            file: 'shared.yaml',
          ),
          const NoBeforeState(),
        );
      },
    );

    test('says of a file that the commit of the mark holds and that is not '
        'text in UTF-8 that it could not be read, and of a directory of '
        'its name the same: the configuration reader could read neither '
        'then', () {
      final repository = ThrowawayRepository.create()
        ..write('shared.yaml/a.txt', 'a\n');
      File(
        p.join(repository.root, 'analysis_options.yaml'),
      ).writeAsBytesSync(const [0x23, 0x20, 0x63, 0x61, 0x66, 0xe9, 0x0a]);
      final base = ChangeBase.commit(repository.commit());
      repository.write('analysis_options.yaml', 'assay:\n  exclude: []\n');
      Uri addressOf(String file) => p.toUri(p.join(repository.root, file));
      final source = _sourceOf(repository.root, base: base);

      expect(
        source.optionsFileBefore(
          addressOf('analysis_options.yaml'),
          file: 'analysis_options.yaml',
        ),
        const UnreadableBeforeState(),
      );
      expect(
        source.optionsFileBefore(addressOf('shared.yaml'), file: 'shared.yaml'),
        const UnreadableBeforeState(),
      );
      // Any other file is read as far as it is text.
      expect(
        source.beforeStateOf('analysis_options.yaml'),
        const BeforeText('# caf�\n'),
      );
    });

    test('is the file at the commit of the mark for a file above the project '
        'that the repository holds, by its path from the project root: a '
        'project below the root of the repository can read its '
        'configuration from the options file of the whole repository', () {
      final repository = ThrowawayRepository.create()
        ..write('analysis_options.yaml', 'assay:\n  exclude: []\n')
        ..write('packages/shared/lib/all.yaml', 'assay:\n  exclude: [a]\n')
        ..write('packages/app/analysis_options.yaml', 'include: ../../x\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('analysis_options.yaml', 'assay:\n  exclude: [lib/**]\n')
        ..commit('A commit of the change')
        ..delete('packages/shared/lib/all.yaml')
        ..write('added.yaml', 'assay:\n  exclude: [b]\n');
      final root = p.join(repository.root, 'packages', 'app');
      Uri addressOf(String file) => p.toUri(p.normalize(p.join(root, file)));
      BeforeState before(String file) => _sourceOf(
        root,
        base: base,
      ).optionsFileBefore(addressOf(file), file: file);

      expect(
        before('../../analysis_options.yaml'),
        const BeforeText('assay:\n  exclude: []\n'),
      );
      expect(
        before('../shared/lib/all.yaml'),
        const BeforeText('assay:\n  exclude: [a]\n'),
      );
      expect(
        before('analysis_options.yaml'),
        const BeforeText('include: ../../x\n'),
      );
      // What the repository did not hold then is taken as it is now: a
      // file above the project that git does not track is not the
      // project's to account for.
      expect(before('../../added.yaml'), const UnknownBeforeState());
    });

    test('is not known for a file outside the repository, and for one that '
        'is no file anywhere, such as the preset of a package the project '
        'does not have: git holds nothing of either', () {
      final outer = temporaryDirectory();
      writeFile(outer, 'shared.yaml', 'assay:\n  exclude: []\n');
      Directory(p.join(outer, 'repository')).createSync();
      final repository = ThrowawayRepository.at(p.join(outer, 'repository'))
        ..write('app/analysis_options.yaml', 'include: ../../shared.yaml\n')
        ..commit();
      final source = _sourceOf(p.join(repository.root, 'app'));

      expect(
        source.optionsFileBefore(
          p.toUri(p.join(outer, 'shared.yaml')),
          file: '../../shared.yaml',
        ),
        const UnknownBeforeState(),
      );
      expect(
        source.optionsFileBefore(
          Uri.parse('package:assay_lints/core.yaml'),
          file: null,
        ),
        const UnknownBeforeState(),
      );
    });
  });

  group('the before-state from git', () {
    test('of a file is its content at the commit of the mark, also when a '
        'commit has changed the file since', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/modified.dart', 'int before = 1;\n')
        ..write('lib/committed.dart', '// ignore: a_rule\nint before = 1;\n')
        ..write('lib/deleted.dart', 'int gone = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/committed.dart', 'int between = 2;\n')
        ..commit('A commit of the change')
        ..write('lib/committed.dart', 'int after = 3;\n')
        ..write('lib/modified.dart', 'int after = 2;\n')
        ..delete('lib/deleted.dart');

      final source = _sourceOf(repository.root, base: base);

      expect(
        source.beforeStateOf('lib/modified.dart'),
        const BeforeText('int before = 1;\n'),
      );
      expect(
        source.beforeStateOf('lib/committed.dart'),
        const BeforeText('// ignore: a_rule\nint before = 1;\n'),
      );
      expect(
        source.beforeStateOf('lib/deleted.dart'),
        const BeforeText('int gone = 1;\n'),
      );
    });

    test('is none for a file that did not exist at the commit of the mark', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/old.dart', 'int old = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/committed.dart', 'int created = 1;\n')
        ..commit('A commit of the change')
        ..write('lib/untracked.dart', 'int created = 2;\n');

      final source = _sourceOf(repository.root, base: base);

      expect(source.beforeStateOf('lib/committed.dart'), const NoBeforeState());
      expect(source.beforeStateOf('lib/untracked.dart'), const NoBeforeState());
      expect(source.beforeStateOf('lib/never.dart'), const NoBeforeState());
      expect(
        source.beforeStateOf('lib'),
        const NoBeforeState(),
        reason: 'A directory is no file.',
      );
    });

    test('of the baseline is the baseline file at the commit of the mark', () {
      const before = '{"schema": "assay.baseline/1", "entries": []}\n';
      final repository = ThrowawayRepository.create()
        ..write('assay_baseline.json', before);
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('assay_baseline.json', '{"schema": "assay.baseline/1"}\n')
        ..commit('A commit of the change');

      final source = _sourceOf(repository.root, base: base);

      expect(source.baselineBefore(), const BeforeText(before));
    });

    test('of the baseline is no baseline where the file did not exist at '
        'the commit of the mark', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int a = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('assay_baseline.json', '{"schema": "assay.baseline/1"}\n')
        ..commit('A commit of the change');

      final source = _sourceOf(repository.root, base: base);

      expect(source.baselineBefore(), const NoBeforeState());
    });

    test('can be asked for any file of the project, by its path from the '
        'project root', () {
      const options = 'include: package:assay_lints/core.yaml\n';
      final repository = ThrowawayRepository.create()
        ..write('analysis_options.yaml', 'include: of_the_repository.yaml\n')
        ..write('assay_baseline.json', 'of the repository\n')
        ..write('app/analysis_options.yaml', options)
        ..write('app/lib/we*rd [name] ü.dart', 'int weird = 1;\n')
        ..write('app/lib/weird.dart', 'int plain = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('app/analysis_options.yaml', 'include: another.yaml\n')
        ..write('app/lib/we*rd [name] ü.dart', 'int changed = 2;\n');

      final source = _sourceOf(p.join(repository.root, 'app'), base: base);

      expect(
        source.beforeStateOf('analysis_options.yaml'),
        const BeforeText(options),
      );
      expect(
        source.beforeStateOf('lib/we*rd [name] ü.dart'),
        const BeforeText('int weird = 1;\n'),
      );
      expect(source.beforeStateOf('lib/we*.dart'), const NoBeforeState());
      expect(source.baselineBefore(), const NoBeforeState());
      expect(source.changedFiles(), [
        'analysis_options.yaml',
        'lib/we*rd [name] ü.dart',
      ]);
    });

    test('cannot be asked for a path that is not inside the project', () {
      final repository = ThrowawayRepository.create()
        ..write('outside.dart', 'int outside = 1;\n')
        ..write('app/lib/a.dart', 'int a = 1;\n');
      final base = ChangeBase.commit(repository.commit());

      final source = _sourceOf(p.join(repository.root, 'app'), base: base);

      for (final path in [
        '../outside.dart',
        'lib/../../outside.dart',
        p.join(repository.root, 'outside.dart'),
        '.',
        '',
      ]) {
        expect(
          () => source.beforeStateOf(path),
          throwsArgumentError,
          reason: 'the path `$path`',
        );
      }
    });

    test('is none for every file where the commit of the mark is a repository '
        'with no commit', () {
      final repository = ThrowawayRepository.create();
      final base = _sourceOf(repository.root).base;
      repository
        ..write('lib/committed.dart', 'int committed = 1;\n')
        ..write('assay_baseline.json', '{"schema": "assay.baseline/1"}\n')
        ..commit('A commit of the change');

      final source = _sourceOf(repository.root, base: base);

      expect(source.beforeStateOf('lib/committed.dart'), const NoBeforeState());
      expect(source.baselineBefore(), const NoBeforeState());
    });
  });
}
