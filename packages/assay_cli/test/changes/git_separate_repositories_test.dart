/// The repositories below a project that are separate from the one the
/// project is in: a submodule and a nested repository. The source of
/// changed files from git names no file inside one, and says which of them
/// hold a change. Each repository is a throwaway one in a temporary
/// directory outside the project.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/throwaway_repository.dart';

GitChangedFiles _sourceOf(String root, {required SessionBase base}) {
  final source = GitChangedFiles.of(root, base: base, git: hermeticGit);
  if (source == null) fail('`$root` is taken to be in no repository.');
  return source;
}

/// A repository of its own at [path] in [outer], with one committed file,
/// `lib/inner.dart`. The outer repository does not know it yet.
ThrowawayRepository _repositoryAt(ThrowawayRepository outer, String path) {
  final directory = p.joinAll([outer.root, ...p.posix.split(path)]);
  Directory(directory).createSync(recursive: true);
  return ThrowawayRepository.at(directory)
    ..write('lib/inner.dart', 'int inner = 1;\n')
    ..commit('The first commit of the inner repository');
}

/// An outer repository with `lib/outer.dart` and a submodule at
/// `packages/shared`, all of it committed: the outer repository holds the
/// commit of the inner one that is checked out.
({ThrowawayRepository outer, ThrowawayRepository inner, SessionBase base})
_withSubmodule() {
  final outer = ThrowawayRepository.create()
    ..write('lib/outer.dart', 'int outer = 1;\n');
  final inner = _repositoryAt(outer, 'packages/shared');
  // Git takes a repository that is added for a submodule.
  outer.git(['add', 'packages/shared']);
  expect(
    outer.git(['ls-files', '--stage', 'packages/shared']),
    startsWith('160000 '),
  );
  return (outer: outer, inner: inner, base: SessionBase.commit(outer.commit()));
}

/// Every file below [root], those of the repositories themselves among
/// them: by its path, what it holds and when it was last written.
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
  group('the source of changed files from git names the separate '
      'repositories below the project that hold a change:', () {
    test('a submodule with a file that differs from its commit at the '
        'session base, while no file inside it is a changed file', () {
      final (:outer, :inner, :base) = _withSubmodule();
      inner.write('lib/inner.dart', 'int inner = 2;\n');

      final source = _sourceOf(outer.root, base: base);

      expect(source.changedFiles(), isEmpty);
      expect(source.separateRepositoriesWithChanges(), ['packages/shared']);
    });

    test('a submodule with a new file that it does not track yet', () {
      final (:outer, :inner, :base) = _withSubmodule();
      inner.write('lib/added.dart', 'int added = 1;\n');

      expect(
        _sourceOf(outer.root, base: base).separateRepositoriesWithChanges(),
        ['packages/shared'],
      );
    });

    test('a submodule in which the session committed: its commit is not '
        'the one the session base holds, whether or not the outer '
        'repository holds the new one by now', () {
      final (:outer, :inner, :base) = _withSubmodule();
      inner
        ..write('lib/inner.dart', 'int inner = 2;\n')
        ..commit('A commit of the agent in the inner repository');

      final uncommitted = _sourceOf(
        outer.root,
        base: base,
      ).separateRepositoriesWithChanges();
      outer.commit('A commit of the agent that holds the new commit');
      final committed = _sourceOf(
        outer.root,
        base: base,
      ).separateRepositoriesWithChanges();

      expect(uncommitted, ['packages/shared']);
      expect(committed, ['packages/shared']);
    });

    test('a submodule that was added after the session base, with every '
        'file in it', () {
      final outer = ThrowawayRepository.create()
        ..write('lib/outer.dart', 'int outer = 1;\n');
      final base = SessionBase.commit(outer.commit());
      _repositoryAt(outer, 'packages/shared');
      outer.git(['add', 'packages/shared']);

      expect(
        _sourceOf(outer.root, base: base).separateRepositoriesWithChanges(),
        ['packages/shared'],
      );
    });

    test('a nested repository that git leaves out of its untracked files, '
        'with a file that differs from the commit checked out in it', () {
      final outer = ThrowawayRepository.create()
        ..write('lib/outer.dart', 'int outer = 1;\n');
      final base = SessionBase.commit(outer.commit());
      final nested = _repositoryAt(outer, 'vendor/tool');
      final clean = _sourceOf(
        outer.root,
        base: base,
      ).separateRepositoriesWithChanges();
      nested.write('lib/inner.dart', 'int inner = 2;\n');

      final source = _sourceOf(outer.root, base: base);

      expect(clean, isEmpty);
      expect(source.changedFiles(), isEmpty);
      expect(source.separateRepositoriesWithChanges(), ['vendor/tool']);
    });

    test('and none where nothing changed in the submodule', () {
      final (:outer, inner: _, :base) = _withSubmodule();
      outer.write('lib/outer.dart', 'int outer = 2;\n');

      final source = _sourceOf(outer.root, base: base);

      expect(source.changedFiles(), ['lib/outer.dart']);
      expect(source.separateRepositoriesWithChanges(), isEmpty);
    });

    test('by its path from the project root, for a project below the root '
        'of the repository', () {
      final outer = ThrowawayRepository.create()
        ..write('app/lib/outer.dart', 'int outer = 1;\n');
      final inner = _repositoryAt(outer, 'app/packages/shared');
      _repositoryAt(outer, 'elsewhere/shared');
      outer.git(['add', 'app/packages/shared', 'elsewhere/shared']);
      final base = SessionBase.commit(outer.commit());
      inner.write('lib/inner.dart', 'int inner = 2;\n');
      File(
        p.join(outer.root, 'elsewhere', 'shared', 'lib', 'inner.dart'),
      ).writeAsStringSync('int inner = 3;\n');

      expect(
        _sourceOf(
          p.join(outer.root, 'app'),
          base: base,
        ).separateRepositoriesWithChanges(),
        ['packages/shared'],
      );
    });

    test('only reads: the repositories and the working trees are as they '
        'were, byte for byte', () {
      final (:outer, :inner, :base) = _withSubmodule();
      final nested = _repositoryAt(outer, 'vendor/tool');
      inner
        ..write('lib/inner.dart', 'int inner = 2;\n')
        ..write('lib/staged.dart', 'int staged = 1;\n')
        ..git(['add', 'lib/staged.dart'])
        // As it was, at another time: git would bring its index up to date
        // for this file if it were asked the everyday way.
        ..write('lib/rewritten.dart', 'int same = 1;\n');
      nested
        ..write('lib/rewritten.dart', 'int same = 1;\n')
        ..commit('With a file to write again')
        ..write('lib/rewritten.dart', 'int same = 1;\n')
        ..write('lib/untracked.dart', 'int created = 1;\n');
      for (final rewritten in [
        p.join(inner.root, 'lib', 'rewritten.dart'),
        p.join(nested.root, 'lib', 'rewritten.dart'),
      ]) {
        File(
          rewritten,
        ).setLastModifiedSync(DateTime.now().add(const Duration(hours: 1)));
      }
      final before = _everythingIn(outer.root);

      final source = _sourceOf(outer.root, base: base);
      final separate = source.separateRepositoriesWithChanges();
      source
        ..changedFiles()
        ..deletedFiles();

      expect(separate, ['packages/shared', 'vendor/tool']);
      final after = _everythingIn(outer.root);
      expect(after.keys, before.keys);
      for (final MapEntry(key: path, value: stamp) in before.entries) {
        expect(after[path], stamp, reason: 'the file `$path`');
      }
    });
  });

  group('the source of changed files from the session ledger', () {
    test('names no separate repository: it names the files the agent '
        'touched wherever they are', () {
      final root = temporaryDirectory();

      expect(
        LedgerChangedFiles.of(
          root,
          session: 'abc123',
        ).separateRepositoriesWithChanges(),
        isEmpty,
      );
    });
  });
}
