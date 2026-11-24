import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/fake_marker.dart';
import '../support/files.dart';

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
Future<void> _record(
  String root,
  String file,
  FileChange change, {
  DateTime? at,
}) => _recordTouch(
  root,
  FileTouch(session: _session, file: file, change: change),
  at: at,
);

/// Records [touch] in the session ledger of the project at [root], at the
/// moment [at], with [marker] taking the mark: a marker of its own unless
/// given.
Future<void> _recordTouch(
  String root,
  FileTouch touch, {
  DateTime? at,
  FakeMarker? marker,
}) => recordFileTouch(
  projectRoot: root,
  touch: touch,
  means: ObservationMeans(
    marker: marker ?? FakeMarker(),
    now: () => at ?? _first,
  ),
);

/// The session ledger of the session [session] of the project at [root].
SessionLedger _ledgerOf(String root, [String session = _session]) =>
    SessionLedger.of(SessionStore(root).read(session));

/// The text a touched file held before, as the ledger holds it: `null`
/// where it holds none.
String? _textBefore(TouchedFile file) => switch (file.before) {
  BeforeText(:final text) => text,
  _ => null,
};

void main() {
  group('the session ledger, of a file the agent touched for the first '
      'time,', () {
    test('holds its path, when it was touched, that it existed before, and '
        'the text it held before the edit: the earlier content is '
        'recovered from the old and the new text', () async {
      final root = temporaryDirectory();
      writeFile(
        root,
        'lib/a.dart',
        _before.replaceFirst(_replaced, _replacement),
      );

      await _record(
        root,
        pathIn(root, 'lib/a.dart'),
        const TextReplaced(before: _replaced, after: _replacement),
      );

      final file = _ledgerOf(root).files.single;
      expect(file.path, 'lib/a.dart');
      expect(file.firstTouched, _first);
      expect(file.existedBefore, isTrue);
      expect(_textBefore(file), _before);
    });

    test('holds that a newly created file did not exist before', () async {
      final root = temporaryDirectory();
      const content = '// ignore_for_file: assay/avoid_dynamic\ndynamic n;\n';
      writeFile(root, 'lib/new.dart', content);

      await _record(
        root,
        pathIn(root, 'lib/new.dart'),
        const FileWritten(existedBefore: false),
      );

      final file = _ledgerOf(root).files.single;
      expect(file.path, 'lib/new.dart');
      expect(file.existedBefore, isFalse);
      expect(file.before, isA<NoBeforeState>());
    });

    test('says before-state unknown for a full overwrite of a file that '
        'existed: its earlier content is not carried', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', _before);

      await _record(
        root,
        pathIn(root, 'lib/a.dart'),
        const FileWritten(existedBefore: true),
      );

      final file = _ledgerOf(root).files.single;
      expect(file.existedBefore, isTrue);
      expect(file.before, isA<UnknownBeforeState>());
    });

    test('says before-state unknown for an edit whose earlier content '
        'cannot be recovered: the new text stands in several places, the '
        'edit put nothing in, or the file no longer holds the new '
        'text', () async {
      final root = temporaryDirectory();
      const twice = 'int a = 2;\nint b = 1;\nint a = 2;\n';
      writeFile(root, 'lib/several.dart', twice);
      writeFile(root, 'lib/taken_out.dart', 'int a = 1;\n');
      writeFile(root, 'lib/changed_since.dart', 'int a = 3;\n');
      const edit = TextReplaced(before: 'int a = 1;', after: 'int a = 2;');

      await _record(root, pathIn(root, 'lib/several.dart'), edit);
      await _record(
        root,
        pathIn(root, 'lib/taken_out.dart'),
        const TextReplaced(before: '// ignore: unused_element\n', after: ''),
      );
      await _record(root, pathIn(root, 'lib/changed_since.dart'), edit);
      // A file that is gone again by the time the hook runs.
      await _record(root, pathIn(root, 'lib/gone.dart'), edit);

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
        expect(file.before, isA<UnknownBeforeState>(), reason: file.path);
      }
    });

    test('recovers the earlier content of an edit that took a text out, '
        'where what it put in stands in one place', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'dynamic b;\n');

      await _record(
        root,
        pathIn(root, 'lib/a.dart'),
        const TextReplaced(
          before: '// ignore: assay/avoid_dynamic\ndynamic b;\n',
          after: 'dynamic b;\n',
        ),
      );

      expect(
        _textBefore(_ledgerOf(root).files.single),
        '// ignore: assay/avoid_dynamic\ndynamic b;\n',
      );
    });

    test('recovers the earlier content of an edit that only added a text, '
        'whole, with the suppressions for a file and for one '
        'location', () async {
      final root = temporaryDirectory();
      const before = '''
// ignore_for_file: type=lint, unused_import
int a(int? value) => value!; // ignore: assay/avoid_non_null_assertion
''';
      writeFile(root, 'lib/a.dart', '$before\nint added = 1;\n');

      await _record(
        root,
        pathIn(root, 'lib/a.dart'),
        const TextReplaced(before: '', after: '\nint added = 1;\n'),
      );

      expect(_textBefore(_ledgerOf(root).files.single), before);
    });

    test('keeps nothing of what a file that is not Dart source held, '
        'whatever was done to it', () async {
      final root = temporaryDirectory();
      writeFile(root, 'analysis_options.yaml', '# ignore: nothing\n');
      writeFile(root, 'README.md', 'A text.\n');

      await _record(
        root,
        pathIn(root, 'analysis_options.yaml'),
        const FileWritten(existedBefore: true),
      );
      await _record(
        root,
        pathIn(root, 'README.md'),
        const TextReplaced(before: 'An old text.', after: 'A text.'),
      );

      for (final file in _ledgerOf(root).files) {
        expect(file.existedBefore, isTrue, reason: file.path);
        expect(file.before, isA<BeforeNotKept>(), reason: file.path);
      }
    });
  });

  group('the session ledger, of a file the agent touches again,', () {
    test('changes nothing in its record: not the time, and not the text '
        'it held before the first touch', () async {
      final root = temporaryDirectory();
      final path = pathIn(root, 'lib/a.dart');
      writeFile(
        root,
        'lib/a.dart',
        _before.replaceFirst(_replaced, _replacement),
      );
      await _record(
        root,
        path,
        const TextReplaced(before: _replaced, after: _replacement),
      );
      final state = File(
        pathIn(root, '${SessionStore.directory}/s-$_session.json'),
      );
      final stored = state.readAsStringSync();

      writeFile(root, 'lib/a.dart', 'int rewritten = 1;\n');
      await _record(
        root,
        path,
        const FileWritten(existedBefore: true),
        at: _later,
      );
      await _record(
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
      expect(_textBefore(file), _before);
      expect(state.readAsStringSync(), stored);
    });
  });

  group('the session ledger names a touched file', () {
    test('by its path relative to the project root, with forward slashes, '
        'however the agent names it', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/src/a.dart', 'int a = 1;\n');
      writeFile(root, 'lib/src/b.dart', 'int b = 1;\n');
      writeFile(root, 'lib/src/c.dart', 'int c = 1;\n');
      const written = FileWritten(existedBefore: false);

      await _record(root, pathIn(root, 'lib/src/a.dart'), written);
      await _record(root, joinPath(['lib', 'src', 'b.dart']), written);
      await _record(root, pathIn(root, 'lib/other/../src/c.dart'), written);

      expect(
        [for (final file in _ledgerOf(root).files) file.path],
        ['lib/src/a.dart', 'lib/src/b.dart', 'lib/src/c.dart'],
      );
    });

    test('once, also when the agent reaches the project through a '
        'link', () async {
      final root = temporaryDirectory();
      final link = joinPath([temporaryDirectory(), 'linked']);
      Link(link).createSync(root);
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      const written = FileWritten(existedBefore: false);

      await _record(root, pathIn(link, 'lib/a.dart'), written);
      await _record(root, pathIn(root, 'lib/a.dart'), written, at: _later);
      // The command runs in the directory as the agent names it.
      await _record(link, pathIn(root, 'lib/a.dart'), written, at: _later);

      final file = _ledgerOf(root).files.single;
      expect(file.path, 'lib/a.dart');
      expect(file.firstTouched, _first);
    });

    test('not at all when it is outside the project: the session is '
        'observed and nothing else is recorded', () async {
      final root = temporaryDirectory();
      final outside = temporaryDirectory();
      writeFile(outside, 'a.dart', 'int a = 1;\n');
      const written = FileWritten(existedBefore: false);

      await _record(root, pathIn(outside, 'a.dart'), written);
      await _record(root, joinPath(['..', 'a.dart']), written);
      await _record(root, root, written);

      final ledger = _ledgerOf(root);
      expect(ledger.files, isEmpty);
      expect(ledger.firstObserved, _first);
    });
  });

  group('the session ledger of a session', () {
    test('holds when the session was first observed and its mark, both '
        'taken by the first touch and never again', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, 'lib/b.dart', 'int b = 1;\n');
      const written = FileWritten(existedBefore: false);
      final first = FakeMarker(label: 'first');
      final second = FakeMarker(label: 'second');

      await _recordTouch(
        root,
        FileTouch(
          session: _session,
          file: pathIn(root, 'lib/a.dart'),
          change: written,
        ),
        marker: first,
      );
      await _recordTouch(
        root,
        FileTouch(
          session: _session,
          file: pathIn(root, 'lib/b.dart'),
          change: written,
        ),
        at: _later,
        marker: second,
      );

      final ledger = _ledgerOf(root);
      expect(ledger.firstObserved, _first);
      expect(first.calls, hasLength(1));
      expect(second.calls, isEmpty);
      expect(
        FakeMarker.read(pathIn(root, ledger.mark?.path ?? ''))['label'],
        'first',
      );
      expect(
        [for (final file in ledger.files) (file.path, file.firstTouched)],
        [('lib/a.dart', _first), ('lib/b.dart', _later)],
      );
    });

    test('is kept in the per-session store, beside what else is kept for '
        'the session, and each session has its own', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, 'lib/b.dart', 'int b = 1;\n');
      const written = FileWritten(existedBefore: false);
      SessionStore(
        root,
      ).update(_session, (state) => state.withEntry('delivered', ['x']));

      await _record(root, pathIn(root, 'lib/a.dart'), written);
      await _recordTouch(
        root,
        FileTouch(
          session: 'other',
          file: pathIn(root, 'lib/b.dart'),
          change: written,
        ),
      );

      final state = SessionStore(root).read(_session);
      expect(state['delivered'], ['x']);
      expect(state[SessionLedger.entry], isNotNull);
      expect(_ledgerOf(root).files.single.path, 'lib/a.dart');
      expect(_ledgerOf(root, 'other').files.single.path, 'lib/b.dart');
      expect(
        filesBelow(root).where((file) => !file.startsWith('lib/')),
        everyElement(startsWith('.dart_tool/assay_agent/')),
      );
    });

    test('is empty for a session that was never observed', () {
      final ledger = _ledgerOf(temporaryDirectory());

      expect(ledger.firstObserved, isNull);
      expect(ledger.mark, isNull);
      expect(ledger.files, isEmpty);
    });

    test('is not written over a state that cannot be read', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, '${SessionStore.directory}/s-$_session.json', 'not JSON');

      await expectLater(
        _record(
          root,
          pathIn(root, 'lib/a.dart'),
          const FileWritten(existedBefore: false),
        ),
        throwsA(isA<SessionStoreException>()),
      );
      expect(
        File(
          pathIn(root, '${SessionStore.directory}/s-$_session.json'),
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
              'before': {'kind': 'unknown'},
            },
          },
        },
        'no-before': {
          'files': {
            'lib/a.dart': {
              'firstTouched': '2026-11-22T10:00:00.000Z',
              'before': {'kind': 'text'},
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

    test('comes back as it was stored, each kind of before-state', () {
      final store = SessionStore(temporaryDirectory());
      final files = [
        TouchedFile(
          path: 'a.txt',
          firstTouched: _first,
          before: const BeforeNotKept(),
        ),
        TouchedFile(
          path: 'lib/a.dart',
          firstTouched: _first,
          before: const BeforeText('int a = 1;\n'),
        ),
        TouchedFile(
          path: 'lib/b.dart',
          firstTouched: _later,
          before: const NoBeforeState(),
        ),
        TouchedFile(
          path: 'lib/c.dart',
          firstTouched: _later,
          before: const UnknownBeforeState(),
        ),
      ];
      store.update(
        _session,
        (state) => files
            .fold(SessionLedger.of(state), (ledger, f) => ledger.touching(f))
            .storedIn(state),
      );

      final read = SessionLedger.of(store.read(_session)).files;

      expect(
        [for (final file in read) '$file'],
        [for (final file in files) '$file'],
      );
    });
  });
}
