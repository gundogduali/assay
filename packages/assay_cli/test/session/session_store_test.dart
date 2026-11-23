@Tags(['processes'])
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/fixtures.dart';
import '../support/json_values.dart';

/// A project root in a temporary directory, deleted when the test is over.
String _temporaryRoot() {
  final root = Directory.systemTemp.createTempSync('assay_session_store_');
  addTearDown(() => root.deleteSync(recursive: true));
  return root.resolveSymbolicLinksSync();
}

/// Every file below [root], by its path relative to it, with forward
/// slashes.
List<String> _filesBelow(String root) => [
  for (final entity in Directory(root).listSync(recursive: true))
    if (entity is File)
      p.posix.joinAll(p.split(p.relative(entity.path, from: root))),
]..sort();

void main() {
  final programs = CompiledPrograms();

  group('the per-session store', () {
    test('gives back what was written for a session, to another command '
        'as well', () {
      final root = _temporaryRoot();
      const entry = {
        'text': 'a text',
        'number': 3,
        'flag': true,
        'nothing': null,
        'list': ['one', 2],
      };

      final written = SessionStore(
        root,
      ).update('session-1', (state) => state.withEntry('an entry', entry));
      final read = SessionStore(root).read('session-1');

      expect(written['an entry'], entry);
      expect(read.session, 'session-1');
      expect(read['an entry'], entry);
    });

    test('has nothing for a session that nothing was written for', () {
      final state = SessionStore(_temporaryRoot()).read('never seen');

      expect(state.session, 'never seen');
      expect(state.isEmpty, isTrue);
      expect(state['delivered'], isNull);
    });

    test('keeps the entries of a session that a write does not name', () {
      final store = SessionStore(_temporaryRoot())
        ..update('session-1', (state) => state.withEntry('base', 'abc123'))
        ..update('session-1', (state) => state.withEntry('delivered', ['x']));

      final state = store.read('session-1');
      expect(state['base'], 'abc123');
      expect(state['delivered'], ['x']);
      expect(state.isEmpty, isFalse);
    });

    test('hands a write the state as it is in the store', () {
      final store = SessionStore(_temporaryRoot())
        ..update('session-1', (state) => state.withEntry('count', 1));

      final state = store.update(
        'session-1',
        (state) => state.withEntry('count', jsonInt(state['count']) + 1),
      );

      expect(state['count'], 2);
    });

    test('writes nothing when a write hands back the state it was given', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('never-written', (state) => state)
        ..update('session-1', (state) => state.withEntry('entry', 'kept'));
      // A time long ago, so that a file written again is told from it.
      final file = File(
        p.joinAll([
          root,
          ...p.posix.split(SessionStore.directory),
          's-session-1.json',
        ]),
      )..setLastModifiedSync(DateTime.utc(2020));

      final state = store.update('session-1', (state) => state);

      expect(state['entry'], 'kept');
      expect(file.lastModifiedSync().toUtc(), DateTime.utc(2020));
      expect(
        _filesBelow(root),
        isNot(contains(endsWith('never-written.json'))),
      );
    });

    test('keeps two sessions apart, whatever their identifiers are', () {
      final store = SessionStore(_temporaryRoot());
      const sessions = [
        '0b5c8f6e-6d0f-4f43-9a55-0e7e2b0c6a11',
        '0b5c8f6e-6d0f-4f43-9a55-0e7e2b0c6a12',
        'Session',
        'session',
        '../session',
        'a/b',
        r'a\b',
        '',
        'a session with spaces',
      ];

      for (final session in sessions) {
        store.update(session, (state) => state.withEntry('who', session));
      }

      for (final session in sessions) {
        final state = store.read(session);
        expect(state.session, session);
        expect(state['who'], session, reason: 'the session `$session`');
      }
    });

    test('writes under .dart_tool/assay/ of the project and nowhere '
        'else, whatever the identifier of a session is', () {
      final root = _temporaryRoot();
      final project = p.join(root, 'project');
      Directory(project).createSync();

      SessionStore(project)
        ..update('session-1', (state) => state.withEntry('entry', 1))
        ..update('../../outside', (state) => state.withEntry('entry', 2))
        ..update('/absolute', (state) => state.withEntry('entry', 3));

      final files = _filesBelow(root);
      expect(files, isNotEmpty);
      expect(
        files,
        everyElement(startsWith('project/.dart_tool/assay/sessions/')),
      );
    });

    test('leaves no file of its own work behind, and the state as it was '
        'when a write does not come about', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 'kept'));
      final before = _filesBelow(root);

      expect(
        () => store.update('session-1', (state) => throw StateError('no')),
        throwsStateError,
      );
      expect(
        () => store.update(
          'session-1',
          (state) => state.withEntry('entry', Object()),
        ),
        throwsA(anything),
      );

      expect(_filesBelow(root), before);
      expect(store.read('session-1')['entry'], 'kept');
      expect(
        before.where((file) => file.endsWith('.json')),
        hasLength(1),
        reason: 'One file holds the state of the session.',
      );
    });

    test('says which file it cannot read, and does not take it for an '
        'empty state', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1));
      final file = _filesBelow(
        root,
      ).singleWhere((file) => file.endsWith('.json'));
      File(p.join(root, file)).writeAsStringSync('{"schema": "assay.sess');

      expect(
        () => store.read('session-1'),
        throwsA(
          isA<SessionStoreException>().having(
            (exception) => exception.message,
            'message',
            contains(p.basename(file)),
          ),
        ),
      );
      expect(
        () => store.update('session-1', (state) => state),
        throwsA(isA<SessionStoreException>()),
      );
    });

    test('does not read the state of another version of the store', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1));
      final file = _filesBelow(
        root,
      ).singleWhere((file) => file.endsWith('.json'));
      File(p.join(root, file)).writeAsStringSync(
        '{"schema": "assay.session/2", "session": "session-1", '
        '"entries": {}}',
      );

      expect(
        () => store.read('session-1'),
        throwsA(isA<SessionStoreException>()),
      );
    });

    test('loses no write of commands that write at the same time, and '
        'never shows a reader a half-written state', () async {
      final root = _temporaryRoot();
      final signals = _temporaryRoot();
      // A state large enough for a write of it to take a while.
      final padding = 'padding ' * 40000;
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('padding', padding));
      const writers = ['first', 'second', 'third', 'fourth'];
      const writesOfEach = 40;
      String ready(String writer) => p.join(signals, 'ready-$writer');
      final go = p.join(signals, 'go');

      var running = writers.length;
      final writerProgram = await programs.kernelOf(
        'test/support/session_store_writer.dart',
      );
      final runs = Future.wait([
        for (final writer in writers)
          Process.run(Platform.resolvedExecutable, [
            writerProgram,
            root,
            'session-1',
            writer,
            '$writesOfEach',
            ready(writer),
            go,
          ], workingDirectory: packageRoot()).whenComplete(() => running--),
      ]);
      // The writers start writing together, once each of them runs.
      while (running == writers.length &&
          !writers.every((writer) => File(ready(writer)).existsSync())) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      File(go).createSync();
      // A reader beside the writers: every state it reads is a whole one.
      var reads = 0;
      while (running > 0) {
        expect(store.read('session-1')['padding'], padding);
        reads++;
        await Future<void>.delayed(Duration.zero);
      }
      for (final run in await runs) {
        expect(run.exitCode, 0, reason: '${run.stderr}');
      }

      expect(reads, greaterThan(writers.length));
      expect(
        store.read('session-1')['items'],
        unorderedEquals([
          for (final writer in writers)
            for (var index = 0; index < writesOfEach; index++) '$writer-$index',
        ]),
      );
    });
  });

  group('the sessions of the per-session store', () {
    test('are none for a project nothing was written in', () {
      expect(SessionStore(_temporaryRoot()).sessions(), isEmpty);
    });

    test('are the sessions something was written for, each with its '
        'state, whatever their identifiers are', () {
      final root = _temporaryRoot();
      const sessions = ['session-1', 'Session 1/../x', 'b'];
      final store = SessionStore(root);
      for (final session in sessions) {
        store.update(session, (state) => state.withEntry('who', session));
      }

      final listed = SessionStore(root).sessions();

      expect(
        {for (final state in listed) state.session: state['who']},
        {for (final session in sessions) session: session},
      );
    });

    test('are not taken from the files a write leaves beside a state', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1));
      final directory = p.dirname(
        p.join(root, _filesBelow(root).firstWhere((f) => f.endsWith('.json'))),
      );
      File(p.join(directory, 's-other.json.123.new')).writeAsStringSync('{');

      expect(
        [for (final state in store.sessions()) state.session],
        ['session-1'],
      );
    });

    test('say which file cannot be read, and leave no session out in '
        'silence', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1))
        ..update('session-2', (state) => state.withEntry('entry', 2));
      final file = _filesBelow(
        root,
      ).firstWhere((file) => file.endsWith('s-session-2.json'));
      File(p.join(root, file)).writeAsStringSync('{"schema": "assay.sess');

      expect(
        store.sessions,
        throwsA(
          isA<SessionStoreException>().having(
            (exception) => exception.message,
            'message',
            contains('s-session-2.json'),
          ),
        ),
      );
    });

    test('do not hold a state under the name of another session', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1));
      final file = File(
        p.join(
          root,
          _filesBelow(root).firstWhere((file) => file.endsWith('.json')),
        ),
      );
      file.copySync(p.join(file.parent.path, 's-copy.json'));

      expect(store.sessions, throwsA(isA<SessionStoreException>()));
    });
  });

  group('the files of the per-session store', () {
    test('are told by their names, each with the name that stands for its '
        'session: the state, its lock, and a state that a write has not '
        'put in place yet', () {
      final root = _temporaryRoot();
      const sessions = ['session-1', 'Session 1/../x', ''];
      final store = SessionStore(root);
      for (final session in sessions) {
        store.update(session, (state) => state.withEntry('who', session));
      }

      final names = {
        for (final file in _filesBelow(root))
          p.posix.basename(file): SessionStore.sessionNameIn(
            p.posix.basename(file),
          ),
      };

      expect(names, hasLength(6));
      expect(
        names.values.toSet(),
        sessions.map(SessionStore.fileNameOf).toSet(),
      );
      expect(names.keys.where(SessionStore.isLock), hasLength(3));
      expect(SessionStore.sessionNameIn('s-other.json.123.new'), 's-other');
      expect(SessionStore.isLock('s-other.json.123.new'), isFalse);
    });

    test('are no others: a name the store gives no file stands for no '
        'session', () {
      const others = [
        's-a.json.bak',
        's-a.json.lock.old',
        's-a.json.new',
        's-a.json.x1.new',
        's-a.txt',
        's-a',
        'S-A.json',
        's-.json',
        's-a b.json',
        'h-abc.json',
        'a.json',
        'x/s-a.json',
        's-a.json\n',
        '',
      ];

      for (final other in others) {
        expect(SessionStore.sessionNameIn(other), isNull, reason: other);
      }
      expect(SessionStore.isFileName('s-a'), isTrue);
      expect(SessionStore.isFileName('s-a.json'), isFalse);
      expect(SessionStore.isFileName('../s-a'), isFalse);
    });

    test('say when a command last wrote for a session, also one that had '
        'nothing to add: each write marks the lock as modified', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 'kept'));
      final lock = File(
        p.joinAll([
          root,
          ...p.posix.split(SessionStore.directory),
          's-session-1.json.lock',
        ]),
      )..setLastModifiedSync(DateTime.utc(2020));

      store.update('session-1', (state) => state);

      expect(lock.lastModifiedSync().toUtc().year, greaterThan(2020));
    }, testOn: '!windows');

    test('are marked as written at a time without a change to the state, '
        'and nothing is made for a session nothing is kept for', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 'kept'));
      final file = File(
        p.joinAll([
          root,
          ...p.posix.split(SessionStore.directory),
          's-session-1.json',
        ]),
      );
      final text = file.readAsStringSync();
      final before = _filesBelow(root);

      store
        ..touch('session-1', DateTime.utc(2021, 3, 4, 5))
        ..touch('never seen', DateTime.utc(2021, 3, 4, 5));

      expect(file.lastModifiedSync().toUtc(), DateTime.utc(2021, 3, 4, 5));
      expect(file.readAsStringSync(), text);
      expect(_filesBelow(root), before);
    });
  });

  group('removing a session from the per-session store', () {
    /// The names of the files in the directory of the store of [root].
    List<String> filesOf(String root) => [
      for (final file in _filesBelow(root)) p.posix.basename(file),
    ];

    test('is left to the caller while the lock of the session is held, '
        'and the lock goes after it when the caller removed the session', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1))
        ..update('session-2', (state) => state.withEntry('entry', 2));
      final state = File(
        p.joinAll([
          root,
          ...p.posix.split(SessionStore.directory),
          's-session-1.json',
        ]),
      );
      late List<String> during;

      final removed = store.removeUnlessWritten('s-session-1', () {
        state.deleteSync();
        during = filesOf(root);
        return true;
      });

      expect(removed, isTrue);
      expect(during, [
        's-session-1.json.lock',
        's-session-2.json',
        's-session-2.json.lock',
      ]);
      expect(filesOf(root), ['s-session-2.json', 's-session-2.json.lock']);
      expect(store.read('session-1').isEmpty, isTrue);
    });

    test('keeps the lock where the caller finds that the session is to '
        'be kept', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1));
      final before = filesOf(root);

      final removed = store.removeUnlessWritten('s-session-1', () => false);

      expect(removed, isFalse);
      expect(filesOf(root), before);
      expect(store.read('session-1')['entry'], 1);
    });

    test('leaves the store as good as before: the session is written for '
        'anew', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1))
        ..removeUnlessWritten('s-session-1', () => true)
        ..update('session-1', (state) => state.withEntry('again', 2));

      expect(store.read('session-1')['again'], 2);
      expect(filesOf(root), ['s-session-1.json', 's-session-1.json.lock']);
    });

    test('is refused for a name that stands for no session, so that '
        'nothing outside the store is reached', () {
      final root = _temporaryRoot();
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('entry', 1));
      final before = filesOf(root);
      var called = false;

      for (final name in ['session-1', '../s-session-1', 's-session-1.json']) {
        expect(
          () => store.removeUnlessWritten(name, () => called = true),
          throwsArgumentError,
          reason: name,
        );
      }

      expect(called, isFalse);
      expect(filesOf(root), before);
    });
  });

  group('the record of what was delivered, in the per-session store,', () {
    test('is empty for a session that nothing was delivered in', () {
      final store = SessionStore(_temporaryRoot());

      expect(
        DeliveredRecord.of(store.read('session-1')),
        DeliveredRecord.empty,
      );
    });

    test('comes back as it was stored', () {
      final root = _temporaryRoot();
      final record = DeliveredRecord(const ['a fingerprint', 'another']);

      SessionStore(root).update('session-1', record.storedIn);

      expect(DeliveredRecord.of(SessionStore(root).read('session-1')), record);
    });

    test('is stored together with what another gate run of the session '
        'stored in the meantime', () {
      final store = SessionStore(_temporaryRoot());
      // Two gate runs read the record at the same moment.
      final read = DeliveredRecord.of(store.read('session-1'));

      store
        ..update('session-1', read.adding(const ['of the first']).storedIn)
        ..update('session-1', read.adding(const ['of the second']).storedIn);

      expect(DeliveredRecord.of(store.read('session-1')).keys, {
        'of the first',
        'of the second',
      });
    });

    test('is kept apart for each session', () {
      final store = SessionStore(_temporaryRoot())
        ..update('session-1', DeliveredRecord(const ['one']).storedIn);

      expect(
        DeliveredRecord.of(store.read('session-2')),
        DeliveredRecord.empty,
      );
    });

    test('cannot be read from an entry that is no list of texts', () {
      final store = SessionStore(_temporaryRoot())
        ..update(
          'session-1',
          (state) => state.withEntry(DeliveredRecord.entry, {'not': 'a list'}),
        );

      expect(
        () => DeliveredRecord.of(store.read('session-1')),
        throwsA(isA<SessionStoreException>()),
      );
    });
  });
}
