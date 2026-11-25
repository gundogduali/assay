/// The before-states of many files from git, read at once: the same as the
/// before-state of each, with git run twice for every hundred files. Each
/// repository is a throwaway one in a temporary directory outside the
/// project.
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
}
