import 'dart:io';

import 'package:assay/assay.dart';
import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baselines.dart';
import '../support/throwaway_repository.dart';

final _first = DateTime.utc(2026, 11, 22, 10);
final _later = DateTime.utc(2026, 11, 22, 11, 30);

const _session = 'session-1';

/// A file with one suppression, as it was before the session.
const _before = '''
int a(int? value) {
  // The value is checked by the caller.
  // ignore: assay/avoid_non_null_assertion
  return value!;
}
''';

/// The text an edit of [_before] replaces, and what it puts there: a
/// second suppression.
const _replaced = '  return value!;\n}\n';
const _replacement = '''
  return value!;
}

// ignore: assay/avoid_dynamic
dynamic b;
''';

/// Records in the session ledger of the project at [root] that the agent
/// did [change] to [file] at the moment [at], as the hook after an edit
/// does: the file already holds the change.
void _record(
  String root,
  String file,
  FileChange change, {
  DateTime? at,
  String session = _session,
}) => recordFileTouch(
  projectRoot: root,
  touch: FileTouch(session: session, file: file, change: change),
  now: () => at ?? _first,
  git: hermeticGit,
);

/// The session ledger of the session [session] of the project at [root].
SessionLedger _ledgerOf(String root, [String session = _session]) =>
    SessionLedger.of(SessionStore(root).read(session));

/// What a suppression is known by in these tests: its codes, the line of
/// its comment, and the text of the line it applies to.
List<(String, int, String?)> _known(
  Iterable<PlacedSuppression>? suppressions,
) => [
  for (final placed in suppressions ?? const <PlacedSuppression>[])
    (
      placed.suppression.codes.join(', '),
      placed.suppression.line,
      placed.appliesToText,
    ),
];

void main() {
  group('the session ledger, of a file the agent touched for the first '
      'time,', () {
    test('holds its path, when it was touched, that it existed before, and '
        'the suppressions it held before the edit: the earlier content is '
        'recovered from the old and the new text', () {
      final root = temporaryDirectory();
      writeFile(
        root,
        'lib/a.dart',
        _before.replaceFirst(_replaced, _replacement),
      );

      _record(
        root,
        p.join(root, 'lib', 'a.dart'),
        const TextReplaced(before: _replaced, after: _replacement),
      );

      final file = _ledgerOf(root).files.single;
      expect(file.path, 'lib/a.dart');
      expect(file.firstTouched, _first);
      expect(file.existedBefore, isTrue);
      expect(_known(file.suppressionsBefore), [
        ('assay/avoid_non_null_assertion', 3, '  return value!;'),
      ]);
      expect(file.suppressionsBefore?.single.suppression.isJustified, isTrue);
      expect(
        file.suppressionsBefore?.single.suppression.scope,
        SuppressionScope.line,
      );
    });

    test('holds that a newly created file did not exist before and had no '
        'suppressions', () {
      final root = temporaryDirectory();
      const content = '// ignore_for_file: assay/avoid_dynamic\ndynamic n;\n';
      writeFile(root, 'lib/new.dart', content);

      _record(
        root,
        p.join(root, 'lib', 'new.dart'),
        const FileWritten(content: content, existedBefore: false),
      );

      final file = _ledgerOf(root).files.single;
      expect(file.path, 'lib/new.dart');
      expect(file.existedBefore, isFalse);
      expect(file.suppressionsBefore, isEmpty);
      expect(file.before, const NoBeforeState());
    });

    test('says before-state unknown for a full overwrite of a file that '
        'existed: its earlier content is not carried', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', _before);

      _record(
        root,
        p.join(root, 'lib', 'a.dart'),
        const FileWritten(content: _before, existedBefore: true),
      );

      final file = _ledgerOf(root).files.single;
      expect(file.existedBefore, isTrue);
      expect(file.suppressionsBefore, isNull);
      expect(file.before, const UnknownBeforeState());
    });

    test('says before-state unknown for an edit whose earlier content '
        'cannot be recovered: the new text stands in several places, the '
        'edit put nothing in, or the file no longer holds the new text', () {
      final root = temporaryDirectory();
      const twice = 'int a = 2;\nint b = 1;\nint a = 2;\n';
      writeFile(root, 'lib/several.dart', twice);
      writeFile(root, 'lib/taken_out.dart', 'int a = 1;\n');
      writeFile(root, 'lib/changed_since.dart', 'int a = 3;\n');

      _record(
        root,
        p.join(root, 'lib', 'several.dart'),
        const TextReplaced(before: 'int a = 1;', after: 'int a = 2;'),
      );
      _record(
        root,
        p.join(root, 'lib', 'taken_out.dart'),
        const TextReplaced(before: '// ignore: unused_element\n', after: ''),
      );
      _record(
        root,
        p.join(root, 'lib', 'changed_since.dart'),
        const TextReplaced(before: 'int a = 1;', after: 'int a = 2;'),
      );
      // A file that is gone again by the time the hook runs.
      _record(
        root,
        p.join(root, 'lib', 'gone.dart'),
        const TextReplaced(before: 'int a = 1;', after: 'int a = 2;'),
      );

      final ledger = _ledgerOf(root);
      expect(
        [for (final file in ledger.files) file.path],
        [
          'lib/changed_since.dart',
          'lib/gone.dart',
          'lib/several.dart',
          'lib/taken_out.dart',
        ],
      );
      for (final file in ledger.files) {
        expect(file.existedBefore, isTrue, reason: file.path);
        expect(file.before, const UnknownBeforeState(), reason: file.path);
      }
    });

    test('recovers the earlier content of an edit that replaced the text '
        'everywhere, where it stood in one place', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'dynamic b;\n');

      _record(
        root,
        p.join(root, 'lib', 'a.dart'),
        const TextReplaced(
          before: '// ignore: assay/avoid_dynamic\ndynamic b;\n',
          after: 'dynamic b;\n',
          everywhere: true,
        ),
      );

      expect(_known(_ledgerOf(root).files.single.suppressionsBefore), [
        ('assay/avoid_dynamic', 1, 'dynamic b;'),
      ]);
    });

    test('holds the suppressions for a file and for one location, each '
        'with the line it applies to, as the suppression scan reads them', () {
      final root = temporaryDirectory();
      const before = '''
// ignore_for_file: type=lint, unused_import
int a(int? value) => value!; // ignore: assay/avoid_non_null_assertion
''';
      writeFile(root, 'lib/a.dart', '$before\nint added = 1;\n');

      _record(
        root,
        p.join(root, 'lib', 'a.dart'),
        const TextReplaced(before: '', after: '\nint added = 1;\n'),
      );

      final held = _ledgerOf(root).files.single.suppressionsBefore;
      expect(_known(held), [
        ('type=lint, unused_import', 1, null),
        (
          'assay/avoid_non_null_assertion',
          2,
          'int a(int? value) => value!; // ignore: assay/avoid_non_null_assertion',
        ),
      ]);
      expect(held?.first.suppression.scope, SuppressionScope.file);
      expect(held?.last.suppression.isJustified, isFalse);
    });

    test('holds no suppression for a file that is not Dart source, '
        'whatever was done to it', () {
      final root = temporaryDirectory();
      writeFile(root, 'analysis_options.yaml', '# ignore: nothing\n');
      writeFile(root, 'README.md', 'A text.\n');

      _record(
        root,
        p.join(root, 'analysis_options.yaml'),
        const FileWritten(content: '# ignore: nothing\n', existedBefore: true),
      );
      _record(
        root,
        p.join(root, 'README.md'),
        const TextReplaced(before: 'An old text.', after: 'A text.'),
      );

      for (final file in _ledgerOf(root).files) {
        expect(file.existedBefore, isTrue, reason: file.path);
        expect(file.suppressionsBefore, isEmpty, reason: file.path);
      }
    });
  });

  group('the session ledger, of a file the agent touches again,', () {
    test('changes nothing in its record: not the time, and not the '
        'suppressions it held before the first touch', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'lib', 'a.dart');
      writeFile(
        root,
        'lib/a.dart',
        _before.replaceFirst(_replaced, _replacement),
      );
      _record(
        root,
        path,
        const TextReplaced(before: _replaced, after: _replacement),
      );
      final stored = File(
        p.joinAll([
          root,
          ...p.posix.split(SessionStore.directory),
          's-$_session.json',
        ]),
      ).readAsStringSync();

      writeFile(root, 'lib/a.dart', 'int rewritten = 1;\n');
      _record(
        root,
        path,
        const FileWritten(content: 'int rewritten = 1;\n', existedBefore: true),
        at: _later,
      );
      _record(
        root,
        path,
        const TextReplaced(
          before: 'int rewritten = 0;',
          after: 'int rewritten = 1;',
        ),
        at: _later,
      );

      final file = _ledgerOf(root).files.single;
      expect(file.firstTouched, _first);
      expect(_known(file.suppressionsBefore), [
        ('assay/avoid_non_null_assertion', 3, '  return value!;'),
      ]);
      expect(
        File(
          p.joinAll([
            root,
            ...p.posix.split(SessionStore.directory),
            's-$_session.json',
          ]),
        ).readAsStringSync(),
        stored,
      );
    });
  });

  group('the session ledger names a touched file', () {
    test('by its path relative to the project root, with forward slashes, '
        'however the agent names it', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/src/a.dart', 'int a = 1;\n');
      writeFile(root, 'lib/src/b.dart', 'int b = 1;\n');
      writeFile(root, 'lib/src/c.dart', 'int c = 1;\n');
      const written = FileWritten(
        content: 'int a = 1;\n',
        existedBefore: false,
      );

      _record(root, p.join(root, 'lib', 'src', 'a.dart'), written);
      _record(root, p.join('lib', 'src', 'b.dart'), written);
      _record(
        root,
        p.join(root, 'lib', 'other', '..', 'src', 'c.dart'),
        written,
      );

      expect(
        [for (final file in _ledgerOf(root).files) file.path],
        ['lib/src/a.dart', 'lib/src/b.dart', 'lib/src/c.dart'],
      );
    });

    test('once, also when the agent reaches the project through a link', () {
      final root = temporaryDirectory();
      final link = p.join(temporaryDirectory(), 'linked');
      Link(link).createSync(root);
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      const written = FileWritten(
        content: 'int a = 1;\n',
        existedBefore: false,
      );

      _record(root, p.join(link, 'lib', 'a.dart'), written);
      _record(root, p.join(root, 'lib', 'a.dart'), written, at: _later);
      // The command runs in the directory as the agent names it.
      _record(link, p.join(root, 'lib', 'a.dart'), written, at: _later);

      final file = _ledgerOf(root).files.single;
      expect(file.path, 'lib/a.dart');
      expect(file.firstTouched, _first);
    });

    test('not at all when it is outside the project: the session is '
        'observed and nothing else is recorded', () {
      final root = temporaryDirectory();
      final outside = temporaryDirectory();
      writeFile(outside, 'a.dart', 'int a = 1;\n');
      const written = FileWritten(
        content: 'int a = 1;\n',
        existedBefore: false,
      );

      _record(root, p.join(outside, 'a.dart'), written);
      _record(root, p.join('..', 'a.dart'), written);
      _record(root, root, written);

      final ledger = _ledgerOf(root);
      expect(ledger.files, isEmpty);
      expect(ledger.firstObserved, _first);
    });
  });

  group('the session ledger of a session', () {
    test('holds when the session was first observed and the baseline '
        'mark, both taken by the first touch and never again', () {
      final root = temporaryDirectory();
      final baseline = Baseline(entries: [entryOf(file: 'lib/a.dart')]);
      writeFile(root, Baseline.fileName, baseline.toText());
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, 'lib/b.dart', 'int b = 1;\n');
      const written = FileWritten(
        content: 'int a = 1;\n',
        existedBefore: false,
      );

      _record(root, p.join(root, 'lib', 'a.dart'), written);
      writeFile(root, Baseline.fileName, Baseline.empty.toText());
      _record(root, p.join(root, 'lib', 'b.dart'), written, at: _later);

      final ledger = _ledgerOf(root);
      expect(ledger.firstObserved, _first);
      expect(ledger.baselineMark?.before, BeforeText(baseline.toText()));
      expect(
        [for (final file in ledger.files) (file.path, file.firstTouched)],
        [('lib/a.dart', _first), ('lib/b.dart', _later)],
      );
    });

    test('is kept in the per-session store, beside the record of what was '
        'delivered, and each session has its own', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, 'lib/b.dart', 'int b = 1;\n');
      const written = FileWritten(
        content: 'int a = 1;\n',
        existedBefore: false,
      );
      SessionStore(
        root,
      ).update(_session, DeliveredRecord(const ['delivered']).storedIn);

      _record(root, p.join(root, 'lib', 'a.dart'), written);
      _record(root, p.join(root, 'lib', 'b.dart'), written, session: 'other');

      final state = SessionStore(root).read(_session);
      expect(DeliveredRecord.of(state).keys, {'delivered'});
      expect(state[SessionLedger.entry], isNotNull);
      expect(_ledgerOf(root).files.single.path, 'lib/a.dart');
      expect(_ledgerOf(root, 'other').files.single.path, 'lib/b.dart');
      expect(
        [
          for (final entity in Directory(root).listSync(recursive: true))
            if (entity is File) p.relative(entity.path, from: root),
        ].where((file) => !p.isWithin('lib', file)),
        everyElement(
          startsWith(p.joinAll(p.posix.split(SessionStore.directory))),
        ),
      );
    });

    test('is empty for a session that was never observed', () {
      final ledger = _ledgerOf(temporaryDirectory());

      expect(ledger.firstObserved, isNull);
      expect(ledger.baselineMark, isNull);
      expect(ledger.files, isEmpty);
    });

    test('in a repository records the session base with the first touch', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int a = 1;\n');
      final checkedOut = repository.commit();
      repository.write('lib/a.dart', 'int a = 2;\n');

      _record(
        repository.root,
        p.join(repository.root, 'lib', 'a.dart'),
        const TextReplaced(before: 'int a = 1;', after: 'int a = 2;'),
      );

      final state = SessionStore(repository.root).read(_session);
      expect(SessionBase.of(state), SessionBase.commit(checkedOut));
      expect(SessionLedger.of(state).files.single.path, 'lib/a.dart');
    });

    test('is not written over a state that cannot be read', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, '${SessionStore.directory}/s-$_session.json', 'not JSON');

      expect(
        () => _record(
          root,
          p.join(root, 'lib', 'a.dart'),
          const FileWritten(content: 'int a = 1;\n', existedBefore: false),
        ),
        throwsA(isA<SessionStoreException>()),
      );
      expect(
        File(
          p.joinAll([
            root,
            ...p.posix.split(SessionStore.directory),
            's-$_session.json',
          ]),
        ).readAsStringSync(),
        'not JSON',
      );
    });

    test('cannot be read from an entry that is no ledger', () {
      final store = SessionStore(temporaryDirectory());
      final notLedgers = <String, Object?>{
        'a-text': 'lib/a.dart',
        'no-files': {'files': 7},
        'no-record': {
          'files': {'lib/a.dart': 'touched'},
        },
        'no-time': {
          'files': {
            'lib/a.dart': {
              'firstTouched': 'today',
              'existedBefore': true,
              'suppressionsBefore': null,
            },
          },
        },
        'no-suppression': {
          'files': {
            'lib/a.dart': {
              'firstTouched': '2026-11-22T10:00:00.000Z',
              'existedBefore': true,
              'suppressionsBefore': [
                {'codes': 'unused_import'},
              ],
            },
          },
        },
      };

      for (final MapEntry(key: session, value: entry) in notLedgers.entries) {
        store.update(
          session,
          (state) => state.withEntry(SessionLedger.entry, entry),
        );
        expect(
          () => SessionLedger.of(store.read(session)),
          throwsA(isA<SessionStoreException>()),
          reason: 'the session `$session`',
        );
      }
    });
  });
}
