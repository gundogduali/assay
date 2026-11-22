import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baselines.dart';
import '../support/configuration_marks.dart';
import '../support/throwaway_repository.dart';

const _session = 'session-1';

/// Records in the session ledger of the project at [root] that the agent
/// did [change] to the file at [path], a path relative to [root] with
/// forward slashes.
void _record(String root, String path, FileChange change) => recordFileTouch(
  projectRoot: root,
  touch: FileTouch(
    session: _session,
    file: p.joinAll([root, ...p.posix.split(path)]),
    change: change,
  ),
  means: ObservationMeans(
    configurationMark: markOf(root),
    now: () => DateTime.utc(2026, 11, 22, 10),
    git: hermeticGit,
  ),
);

/// The source of changed files that is the session ledger of [_session] in
/// the project at [root].
ChangedFilesSource _sourceOf(String root) =>
    LedgerChangedFiles.of(root, session: _session);

void main() {
  group('the changed files of a project in no repository', () {
    test('are the files in the session ledger that still exist, of '
        'whatever kind, in the order of their paths, and those that are '
        'gone are named apart', () {
      final root = temporaryDirectory();
      const written = FileWritten(existedBefore: false);
      for (final file in [
        'lib/b.dart',
        'lib/a.dart',
        'README.md',
        'gone.dart',
      ]) {
        writeFile(root, file, 'a text\n');
        _record(root, file, written);
      }
      // Written by something the hook does not see: not a changed file.
      writeFile(root, 'lib/unseen.dart', 'int unseen = 1;\n');
      deleteFile(root, 'gone.dart');

      expect(_sourceOf(root).changedFiles(), [
        'README.md',
        'lib/a.dart',
        'lib/b.dart',
      ]);
      expect(_sourceOf(root).deletedFiles(), ['gone.dart']);
    });

    test('are none for a session in which the agent touched nothing, and '
        'for one that was never observed', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      observeSession(
        projectRoot: root,
        session: 'observed',
        by: SessionObserver.sessionStart,
        means: ObservationMeans(
          configurationMark: markOf(root),
          git: hermeticGit,
        ),
      );

      expect(
        LedgerChangedFiles.of(root, session: 'observed').changedFiles(),
        isEmpty,
      );
      expect(_sourceOf(root).changedFiles(), isEmpty);
    });
  });

  group('the before-state the session ledger gives', () {
    test('of a file the agent edited is the suppressions it held before '
        'the first touch', () {
      final root = temporaryDirectory();
      writeFile(
        root,
        'lib/a.dart',
        '// ignore_for_file: unused_element\nint a = 2;\n',
      );
      _record(
        root,
        'lib/a.dart',
        const TextReplaced(before: 'int a = 1;', after: 'int a = 2;'),
      );

      final before = _sourceOf(root).beforeStateOf('lib/a.dart');

      expect(before, isA<BeforeSuppressions>());
      expect(
        [
          for (final placed in (before as BeforeSuppressions).suppressions)
            placed.suppression.codes,
        ],
        [
          ['unused_element'],
        ],
      );
      expect(
        before,
        BeforeSuppressions(
          placedSuppressionsOf(
            '// ignore_for_file: unused_element\nint a = 1;\n',
          ),
        ),
      );
    });

    test('of a file the agent created is none, and of a file it wrote '
        'over is not known', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/new.dart', 'int n = 1;\n');
      writeFile(root, 'lib/over.dart', 'int o = 1;\n');
      _record(root, 'lib/new.dart', const FileWritten(existedBefore: false));
      _record(root, 'lib/over.dart', const FileWritten(existedBefore: true));
      final source = _sourceOf(root);

      expect(source.beforeStateOf('lib/new.dart'), const NoBeforeState());
      expect(source.beforeStateOf('lib/over.dart'), const UnknownBeforeState());
    });

    test('of a file the ledger does not hold is the file as it is: the '
        'ledger knows of no change to it', () {
      final root = temporaryDirectory();
      writeFile(root, 'analysis_options.yaml', 'analyzer: {}\n');
      final source = _sourceOf(root);

      expect(
        source.beforeStateOf('analysis_options.yaml'),
        const BeforeText('analyzer: {}\n'),
      );
      expect(source.beforeStateOf('lib/never.dart'), const NoBeforeState());
    });

    test('is asked by a path inside the project, relative to its root', () {
      final root = temporaryDirectory();
      final source = _sourceOf(root);

      for (final path in ['', '.', '..', '../a.dart', '/a.dart', 'lib/../..']) {
        expect(
          () => source.beforeStateOf(path),
          throwsArgumentError,
          reason: 'the path `$path`',
        );
      }
    });

    test('of the baseline is the baseline mark: the baseline as it was '
        'when the session was first observed, whatever it is now', () {
      final root = temporaryDirectory();
      final baseline = Baseline(entries: [entryOf(file: 'lib/a.dart')]);
      writeFile(root, Baseline.fileName, baseline.toText());
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      _record(root, 'lib/a.dart', const FileWritten(existedBefore: true));
      writeFile(
        root,
        Baseline.fileName,
        baseline.adding([
          fingerprintOf(file: 'lib/b.dart'),
        ], at: DateTime.utc(2026)).toText(),
      );

      final before = _sourceOf(root).baselineBefore();

      expect(before, BeforeText(baseline.toText()));
    });

    test('of the baseline is none for a project that had no baseline file, '
        'and not known for one whose file could not be read', () {
      final none = temporaryDirectory();
      final unreadable = temporaryDirectory();
      writeFile(unreadable, Baseline.fileName, 'not a baseline');
      for (final root in [none, unreadable]) {
        observeSession(
          projectRoot: root,
          session: _session,
          by: SessionObserver.sessionStart,
          means: ObservationMeans(
            configurationMark: markOf(root),
            git: hermeticGit,
          ),
        );
      }

      expect(_sourceOf(none).baselineBefore(), const NoBeforeState());
      expect(
        _sourceOf(unreadable).baselineBefore(),
        const UnknownBeforeState(),
      );
    });

    test('of the baseline is the baseline file as it is for a session that '
        'was never observed: there is no mark to compare with', () {
      final root = temporaryDirectory();
      final baseline = Baseline(entries: [entryOf(file: 'lib/a.dart')]);
      writeFile(root, Baseline.fileName, baseline.toText());

      expect(_sourceOf(root).baselineBefore(), BeforeText(baseline.toText()));
      expect(
        _sourceOf(temporaryDirectory()).baselineBefore(),
        const NoBeforeState(),
      );
    });
  });

  group('the before-state of an options file from the session ledger', () {
    test('is what the configuration mark holds of it: the file as it was '
        'when the session was first observed, whatever it is now, and none '
        'for a file that was not there', () {
      final root = temporaryDirectory();
      const options = 'include: shared.yaml\n';
      writeFile(root, 'analysis_options.yaml', options);
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      _record(root, 'lib/a.dart', const FileWritten(existedBefore: true));
      writeFile(root, 'analysis_options.yaml', 'assay:\n  exclude: []\n');
      writeFile(root, 'shared.yaml', 'assay:\n  exclude: []\n');
      Uri addressOf(String file) => p.toUri(p.join(root, file));

      final source = _sourceOf(root);

      expect(
        source.optionsFileBefore(
          addressOf('analysis_options.yaml'),
          file: 'analysis_options.yaml',
        ),
        const BeforeText(options),
      );
      expect(
        source.optionsFileBefore(addressOf('shared.yaml'), file: 'shared.yaml'),
        const NoBeforeState(),
      );
    });

    test('is not known for a session that has no configuration mark: there '
        'is nothing to compare the file with', () {
      final root = temporaryDirectory();
      writeFile(root, 'analysis_options.yaml', 'assay:\n  exclude: []\n');

      expect(
        _sourceOf(root).optionsFileBefore(
          p.toUri(p.join(root, 'analysis_options.yaml')),
          file: 'analysis_options.yaml',
        ),
        const UnknownBeforeState(),
      );
    });
  });

  group('the session ledger as a source of changed files', () {
    test('cannot be made of a state that cannot be read', () {
      final root = temporaryDirectory();
      writeFile(root, '${SessionStore.directory}/s-$_session.json', 'not JSON');

      expect(
        () => LedgerChangedFiles.of(root, session: _session),
        throwsA(isA<SessionStoreException>()),
      );
    });

    test('answers from the ledger as it was when it was read', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, 'lib/b.dart', 'int b = 1;\n');
      const written = FileWritten(existedBefore: false);
      _record(root, 'lib/a.dart', written);
      final source = _sourceOf(root);

      _record(root, 'lib/b.dart', written);

      expect(source.changedFiles(), ['lib/a.dart']);
      expect(_sourceOf(root).changedFiles(), ['lib/a.dart', 'lib/b.dart']);
    });
  });
}
