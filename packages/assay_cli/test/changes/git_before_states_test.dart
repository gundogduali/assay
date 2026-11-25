/// The before-states of many files from git, read at once: the same as the
/// before-state of each, with git run twice for every hundred files; and
/// the before-state of a file the change renamed, which is what its rename
/// source held. Each repository is a throwaway one in a temporary directory
/// outside the project.
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/throwaway_repository.dart';

/// The source of changed files of the repository [repository], from git
/// as [git] runs it, for a change since [base].
GitChangedFiles _sourceOf(
  ThrowawayRepository repository,
  ChangeBase base, {
  GitProgram? git,
}) =>
    GitChangedFiles.of(repository.root, base: base, git: git ?? hermeticGit) ??
    fail('`${repository.root}` is taken to be in no repository.');

void main() {
  group('the before-states of many files from git', () {
    test('are what the before-state of each is, whatever the file held and '
        'whatever its name', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/modified.dart', 'int before = 1;\n')
        ..write('lib/deleted.dart', 'int gone = 1;\n')
        ..write('lib/empty.dart', '')
        ..write('lib/crlf.dart', 'int a = 1;\r\nint b = 2;\r\n')
        ..write('lib/deep/down/file.dart', 'int deep = 1;\n')
        ..write('lib/a name with * and [x].dart', 'int odd = 1;\n')
        ..write('lib/unchanged.dart', 'int same = 1;\n');
      File(
        p.join(repository.root, 'lib', 'bytes.dart'),
      ).writeAsBytesSync([0x69, 0x6e, 0x74, 0xff, 0xfe, 0x0a]);
      if (!Platform.isWindows) {
        Link(
          p.join(repository.root, 'lib', 'link.dart'),
        ).createSync('unchanged.dart');
      }
      final base = ChangeBase.commit(repository.commit());
      repository
        ..write('lib/modified.dart', 'int after = 2;\n')
        ..delete('lib/deleted.dart')
        ..write('lib/created.dart', 'int created = 1;\n');
      final source = _sourceOf(repository, base);
      final files = [
        'lib/modified.dart',
        'lib/deleted.dart',
        'lib/empty.dart',
        'lib/crlf.dart',
        'lib/deep/down/file.dart',
        'lib/a name with * and [x].dart',
        'lib/bytes.dart',
        'lib/link.dart',
        'lib/created.dart',
        'lib/never.dart',
        'lib/deep',
        './lib/unchanged.dart',
      ];

      final states = source.beforeStatesOf(files);

      expect(states, {
        for (final file in files) file: source.beforeStateOf(file),
      });
      expect(
        states['lib/modified.dart'],
        const BeforeText('int before = 1;\n'),
      );
      expect(states['lib/empty.dart'], const BeforeText(''));
      expect(
        states['lib/crlf.dart'],
        const BeforeText('int a = 1;\r\nint b = 2;\r\n'),
      );
      expect(states['lib/bytes.dart'], const BeforeText('int\uFFFD\uFFFD\n'));
      expect(states['lib/link.dart'], const NoBeforeState());
      expect(states['lib/deep'], const NoBeforeState());
      expect(
        states['./lib/unchanged.dart'],
        const BeforeText('int same = 1;\n'),
      );
    });

    test('are read with two runs of git for every hundred files', () {
      final repository = ThrowawayRepository.create();
      for (var index = 0; index < 250; index++) {
        repository.write('lib/file_$index.dart', 'int value = $index;\n');
      }
      final base = ChangeBase.commit(repository.commit());
      final log = p.join(temporaryDirectory(), 'git.log');
      final source = _sourceOf(repository, base, git: loggedGit(log));
      final files = [
        for (var index = 0; index < 250; index++) 'lib/file_$index.dart',
      ];

      final states = source.beforeStatesOf(files);

      expect(states, {
        for (var index = 0; index < 250; index++)
          'lib/file_$index.dart': BeforeText('int value = $index;\n'),
      });
      final calls = File(log).readAsLinesSync();
      expect(calls.where((call) => call.contains('ls-tree')), hasLength(3));
      expect(calls.where((call) => call.startsWith('show ')), hasLength(3));
    }, testOn: '!windows');
  });

  group('the before-state of a file the change renamed', () {
    // A file of ten lines, so that an edit of one keeps it alike enough
    // for git to take the pair for a rename.
    final text = [
      for (var line = 1; line <= 10; line++) 'int v$line = $line;\n',
    ].join();

    test('is what the file it was renamed from held, by git mv and by a '
        'commit, also where the change edited it besides', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/old.dart', text)
        ..write('lib/src/other.dart', 'int other = 1;\n')
        ..write('lib/committed.dart', text.replaceAll('v', 'w'))
        ..write('lib/edited.dart', text.replaceAll('v', 'x'));
      final base = ChangeBase.commit(repository.commit());
      repository
        ..git(['mv', 'lib/committed.dart', 'lib/src/committed.dart'])
        ..commit()
        ..git(['mv', 'lib/old.dart', 'lib/src/moved.dart'])
        ..git(['mv', 'lib/edited.dart', 'lib/src/edited.dart'])
        ..write(
          'lib/src/edited.dart',
          text.replaceAll('v', 'x').replaceFirst('= 1;', '= 0;'),
        );
      final source = _sourceOf(repository, base);
      final files = [
        'lib/src/moved.dart',
        'lib/src/committed.dart',
        'lib/src/edited.dart',
      ];

      final states = source.beforeStatesOf(files);

      expect(states, {
        'lib/src/moved.dart': BeforeText(text),
        'lib/src/committed.dart': BeforeText(text.replaceAll('v', 'w')),
        'lib/src/edited.dart': BeforeText(text.replaceAll('v', 'x')),
      });
      expect({
        for (final file in files) file: source.beforeStateOf(file),
      }, states);
    });

    test('is none where git knows of no rename: a file moved and not added '
        'to git is a file git does not track, and a new file is new', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/old.dart', text);
      final base = ChangeBase.commit(repository.commit());
      File(
        p.join(repository.root, 'lib', 'old.dart'),
      ).renameSync(p.join(repository.root, 'lib', 'untracked.dart'));
      repository.write('lib/created.dart', 'int created = 1;\n');
      final source = _sourceOf(repository, base);

      expect(
        source.beforeStatesOf(['lib/untracked.dart', 'lib/created.dart']),
        {
          'lib/untracked.dart': const NoBeforeState(),
          'lib/created.dart': const NoBeforeState(),
        },
      );
    });

    test('is asked of git once for the whole change, and not at all where '
        'every file asked for was there before', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', text)
        ..write('lib/src/other.dart', 'int other = 1;\n')
        ..write('lib/b.dart', text.replaceAll('v', 'w'))
        ..write('lib/kept.dart', 'int kept = 1;\n');
      final base = ChangeBase.commit(repository.commit());
      repository
        ..git(['mv', 'lib/a.dart', 'lib/src/a.dart'])
        ..git(['mv', 'lib/b.dart', 'lib/src/b.dart'])
        ..write('lib/kept.dart', 'int kept = 2;\n');
      final log = p.join(temporaryDirectory(), 'git.log');
      final source = _sourceOf(repository, base, git: loggedGit(log));
      List<String> renamesAsked() => [
        for (final call in File(log).readAsLinesSync())
          if (call.contains(' -M ')) call,
      ];

      source.beforeStatesOf(['lib/kept.dart']);
      expect(renamesAsked(), isEmpty);

      source
        ..beforeStatesOf(['lib/src/a.dart'])
        ..beforeStateOf('lib/src/b.dart');
      expect(renamesAsked(), hasLength(1));
    }, testOn: '!windows');
  });
}
