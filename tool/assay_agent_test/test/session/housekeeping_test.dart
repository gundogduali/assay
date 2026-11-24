import 'dart:convert';
import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/files.dart';

final _now = DateTime.utc(2026, 11, 22, 9);

/// A moment that lies [age] before [_now].
DateTime _ago(Duration age) => _now.subtract(age);

final DateTime _old = _ago(const Duration(days: 30));

final DateTime _young = _ago(const Duration(hours: 1));

/// The name that stands for a session whose identifier is not plain.
final String _digest = SessionStore.fileNameOf('A session/with spaces');

/// The sessions to remove of [store], the listing of the directory of the
/// per-session store, [reports], the listing of the directory of the full
/// reports, and [marks], the listing of the directory of the mark files,
/// each a name with the time the file was last modified at: what is
/// removed of each, by the name that stands for the session, and by the
/// name of each directory that holds something of it. [judged] names the
/// current session and the retention period.
Map<String, Map<String, List<String>>> _toRemove({
  Map<String, DateTime> store = const {},
  Map<String, DateTime> reports = const {},
  Map<String, DateTime> marks = const {},
  ({String current, Duration retention}) judged = (
    current: 'the-current-one',
    retention: sessionRetention,
  ),
}) => {
  for (final session in sessionsToRemove(
    {
      SessionDirectory.store: _listed(store),
      SessionDirectory.reports: _listed(reports),
      SessionDirectory.marks: _listed(marks),
    },
    current: judged.current,
    overSince: _now.subtract(judged.retention),
  ))
    session.name: {
      for (final directory in SessionDirectory.values)
        if (session.inDirectory(directory) case final files
            when files.isNotEmpty)
          directory.name: files,
    },
};

/// [files], each a name with the time it was last modified at, as the
/// listing of a directory gives them.
List<ListedFile> _listed(Map<String, DateTime> files) => [
  for (final MapEntry(key: name, value: modified) in files.entries)
    (name: name, modified: modified),
];

/// The file at [path], a path relative to [root] with forward slashes.
File _file(String root, String path) => File(pathIn(root, path));

/// Writes for the session [session] of the project at [root], a full
/// report of each of [reports], and a mark, as if all of it had last been
/// written at [written]. Returns the paths of its files, relative to
/// [root], with forward slashes: the state, its lock, the reports and the
/// mark.
List<String> _session(
  String root,
  String session, {
  required DateTime written,
  List<String> reports = const ['changed'],
}) {
  SessionStore(root).update(session, (state) => state.withEntry('of', session));
  final state =
      '${SessionStore.directory}/${SessionStore.fileNameOf(session)}.json';
  final files = [
    state,
    '$state.lock',
    for (final scope in reports)
      SessionReports.pathOf(scope: scope, session: session),
    MarkFiles.pathOf(session),
  ];
  for (final report in files.skip(2)) {
    writeFile(root, report, 'The full report of $session.\n');
  }
  _age(root, files, written);
  return files;
}

/// Makes [modified] the time each of [files] in [root] was last modified
/// at.
void _age(String root, Iterable<String> files, DateTime modified) {
  for (final file in files) {
    _file(root, file).setLastModifiedSync(modified);
  }
}

/// Everything below [root]: what each file holds, and where each link
/// leads, by the path relative to [root], with forward slashes.
Map<String, List<int>> _contents(String root) => {
  for (final entity in Directory(
    root,
  ).listSync(recursive: true, followLinks: false))
    if (entity is! Directory)
      relativeTo(root, entity.path): switch (entity) {
        Link() => utf8.encode(entity.targetSync()),
        _ => File(entity.path).readAsBytesSync(),
      },
};

/// Starts a program of the test support named [program], as [compiled]
/// compiled it, with [arguments], and waits until it has created the file
/// [ready]. It is killed when the test is over, should it still run.
Future<Process> _started(
  String program,
  List<String> arguments, {
  required String ready,
  required CompiledPrograms compiled,
}) async {
  final process = await Process.start(Platform.resolvedExecutable, [
    await compiled.kernelOf('test/support/$program'),
    ...arguments,
  ], workingDirectory: packageRoot());
  addTearDown(process.kill);
  final errors = process.stderr.transform(utf8.decoder).join();
  process.stdout.drain<void>().ignore();
  var ended = false;
  process.exitCode.whenComplete(() => ended = true).ignore();
  while (!File(ready).existsSync()) {
    if (ended) fail('`$program` ended before it was ready: ${await errors}');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  return process;
}

void main() {
  final programs = CompiledPrograms();

  group('housekeeping, in a project,', () {
    test('keeps a session of whose files the file system does not say '
        'when they were last modified', () {
      final root = temporaryDirectory();
      final unknown = _session(
        root,
        'unknown',
        written: DateTime.fromMillisecondsSinceEpoch(0),
      );
      final over = _session(root, 'over', written: _old);

      keepHouse(projectRoot: root, current: 'the-current-one', now: _now);

      expect(_contents(root).keys, containsAll(unknown));
      expect(_contents(root).keys.toSet().intersection(over.toSet()), isEmpty);
    });

    test('removes the state, the lock, the mark and the full reports of '
        'the sessions that are over, and leaves everything else as it is, byte for '
        'byte', () {
      final root = temporaryDirectory();
      final over = [
        ..._session(
          root,
          'over',
          written: _old,
          reports: SessionReports.scopes.toList(),
        ),
        ..._session(root, 'Over/as well', written: _old),
        '${SessionStore.directory}/s-over.json.4711.new',
      ];
      _session(root, 'young', written: _young);
      _session(root, 'current', written: _old);
      const others = [
        // None of them is named as the plugin names a file of a session.
        '${SessionStore.directory}/notes.json',
        '${SessionStore.directory}/s-over.json.bak',
        '${SessionStore.directory}/s-folder.json/inside.txt',
        '${SessionReports.directory}/mine.txt',
        '${SessionReports.directory}/gate-changed-s-over.txt.bak',
        // The reports of a judgement outside a session.
        '${SessionReports.directory}/gate-changed.txt',
        '${SessionReports.directory}/gate-project.txt',
        '${MarkFiles.directory}/s-over.mark',
        '${MarkFiles.directory}/s-over.12.mark.bak',
        // Named as one, and not where the agent plugin keeps them; the
        // first is where assay itself kept sessions.
        '.dart_tool/assay/sessions/s-over.json',
        '.dart_tool/assay_agent/s-over.json',
        '.dart_tool/assay_agent/other/s-over.json',
        '.dart_tool/assay_agent/other/gate-changed-s-over.txt',
        '.dart_tool/s-over.json',
        's-over.json',
        'gate-changed-s-over.txt',
        HookLog.path,
        'lib/a.dart',
      ];
      for (final file in [over.last, ...others]) {
        writeFile(root, file, 'What `$file` holds.\n');
      }
      _age(root, [over.last, ...others], _old);
      final before = _contents(root);

      keepHouse(projectRoot: root, current: 'current', now: _now);

      expect(before.keys, containsAll(over));
      expect(over, hasLength(11));
      expect(_contents(root), {
        for (final MapEntry(key: file, value: content) in before.entries)
          if (!over.contains(file)) file: content,
      });
    });

    test('removes no link that is named as a file of a session, and '
        'nothing of what it leads to', () {
      final root = temporaryDirectory();
      final elsewhere = temporaryDirectory();
      _session(root, 'young', written: _young);
      writeFile(elsewhere, 'kept.json', '{}\n');
      _age(elsewhere, ['kept.json'], _old);
      Link(
        _file(root, '${SessionStore.directory}/s-linked.json').path,
      ).createSync(joinPath([elsewhere, 'kept.json']));
      final before = _contents(root);

      keepHouse(projectRoot: root, current: 'current', now: _now);

      expect(_contents(root), before);
      expect(before, contains('${SessionStore.directory}/s-linked.json'));
      expect(_contents(elsewhere).keys, ['kept.json']);
    }, testOn: '!windows');

    test('marks the current session as written now: one that goes on '
        'after a long time is not over to the session that starts next, '
        'and is over once the retention period has passed again', () {
      final root = temporaryDirectory();
      final files = _session(root, 'resumed', written: _old);
      const day = Duration(days: 1);

      keepHouse(projectRoot: root, current: 'resumed', now: _now);
      final marked = _file(root, files.first).lastModifiedSync().toUtc();
      keepHouse(projectRoot: root, current: 'another', now: _now.add(day));
      final kept = _contents(root).keys.toList();
      keepHouse(projectRoot: root, current: 'another', now: _now.add(day * 15));

      expect(marked, _now);
      expect(kept, unorderedEquals(files));
      expect(_contents(root), isEmpty);
    });

    test('removes what is left of a session without its state: a full '
        'report, also where the per-session store is gone, and a lock', () {
      final root = temporaryDirectory();
      final reportOnly = SessionReports.pathOf(
        scope: 'project',
        session: 'report-only',
      );
      writeFile(root, reportOnly, 'The full report.\n');
      _age(root, [reportOnly], _old);
      final withStore = temporaryDirectory();
      final [state, lock, report, mark] = _session(
        withStore,
        'lock-only',
        written: _old,
      );
      for (final file in [state, report, mark]) {
        _file(withStore, file).deleteSync();
      }

      keepHouse(projectRoot: root, current: 'current', now: _now);
      keepHouse(projectRoot: withStore, current: 'current', now: _now);

      expect(_contents(root), isEmpty);
      expect(_contents(withStore), isEmpty, reason: lock);
    });

    test(
      'does nothing, and makes nothing, where the agent plugin keeps nothing',
      () {
        final root = temporaryDirectory();
        writeFile(root, 'lib/a.dart', 'int a = 1;\n');

        keepHouse(projectRoot: root, current: 'current', now: _now);

        expect(_contents(root).keys, ['lib/a.dart']);
      },
    );

    test('removes nothing where one of the directories cannot be '
        'listed, and does not fail', () {
      final root = temporaryDirectory();
      _session(root, 'over', written: _old);
      final reports = _file(root, SessionReports.directory).path;
      final states = Directory(
        _file(root, SessionStore.directory).path,
      ).listSync().map((file) => nameOf(file.path)).toSet();
      Process.runSync('chmod', ['000', reports]);
      addTearDown(() => Process.runSync('chmod', ['755', reports]));

      keepHouse(projectRoot: root, current: 'current', now: _now);

      Process.runSync('chmod', ['755', reports]);
      expect(states, {'s-over.json', 's-over.json.lock'});
      expect(_contents(root).keys, hasLength(4));
    }, testOn: '!windows');

    test('passes over a file that cannot be removed, removes the others, '
        'and does not fail', () {
      final root = temporaryDirectory();
      final [state, lock, report, _] = _session(root, 'over', written: _old);
      final reports = _file(root, SessionReports.directory).path;
      Process.runSync('chmod', ['555', reports]);
      addTearDown(() => Process.runSync('chmod', ['755', reports]));

      keepHouse(projectRoot: root, current: 'current', now: _now);

      expect(_contents(root).keys, [report]);
      expect([state, lock], everyElement(isNot(report)));
    }, testOn: '!windows');

    test('cuts a log of the hooks that has grown past its bound', () {
      final root = temporaryDirectory();
      final line = '2026-11-01T10:00:00.000Z after-edit: ${'x' * 200}\n';
      writeFile(root, HookLog.path, line * 2000);

      keepHouse(projectRoot: root, current: 'current', now: _now);

      final length = _file(root, HookLog.path).lengthSync();
      expect(line.length * 2000, greaterThan(HookLog.maximumLength));
      expect(length, lessThanOrEqualTo(HookLog.trimmedLength));
      expect(length, greaterThan(0));
    });

    test('removes nothing of a session that a command writes for at that '
        'moment, however old its files are, and removes it once no '
        'command does', () async {
      final root = temporaryDirectory();
      final signals = temporaryDirectory();
      final files = _session(root, 'held', written: _old);
      final go = File(joinPath([signals, 'go']));
      addTearDown(go.createSync);
      final holder = await _started(
        'session_lock_holder.dart',
        [
          root,
          'held',
          'write',
          joinPath([signals, 'ready']),
          go.path,
        ],
        ready: joinPath([signals, 'ready']),
        compiled: programs,
      );
      // The command opened the lock, which marked it as modified. Old
      // again, nothing but the lock that is held keeps the session.
      _age(root, files, _old);
      final before = _contents(root);

      keepHouse(projectRoot: root, current: 'current', now: _now);
      final whileHeld = _contents(root);
      go.createSync();
      final ended = await holder.exitCode;
      final written = SessionStore(root).read('held')['held'];
      _age(root, files, _old);
      keepHouse(projectRoot: root, current: 'current', now: _now);

      expect(whileHeld, before);
      expect(before.keys, unorderedEquals(files));
      expect(ended, 0);
      expect(written, isTrue);
      expect(_contents(root), isEmpty);
    }, tags: ['processes']);

    test('leaves a command that waited for the lock of a session while '
        'the session was removed with a lock of its own: it writes for '
        'the session anew, and the lock it wrote under is the one the '
        'next command takes', () async {
      final root = temporaryDirectory();
      final signals = temporaryDirectory();
      final [state, lock, ...] = _session(root, 'over', written: _old);
      String signal(String name) => joinPath([signals, name]);
      final go = File(signal('go'));
      addTearDown(go.createSync);
      File(signal('at-once')).createSync();
      final remover = await _started(
        'session_lock_holder.dart',
        [root, 'over', 'remove', signal('removing'), go.path],
        ready: signal('removing'),
        compiled: programs,
      );
      final writer = await _started(
        'session_store_writer.dart',
        [root, 'over', 'late', '1', signal('writing'), signal('at-once')],
        ready: signal('writing'),
        compiled: programs,
      );
      // Time for the writer to open the lock and to wait for it.
      await Future<void>.delayed(const Duration(milliseconds: 500));

      go.createSync();
      final ended = [await remover.exitCode, await writer.exitCode];

      final written = SessionStore(root).read('over');
      expect(ended, [0, 0]);
      expect(written['of'], isNull, reason: 'The state was removed.');
      expect(written['items'], ['late-0']);
      expect(_file(root, state).existsSync(), isTrue);
      expect(_file(root, lock).existsSync(), isTrue);
      expect(_file(root, lock).lengthSync(), 0);
    }, tags: ['processes']);
  });

  group('the sessions that housekeeping removes', () {
    test('have no file among theirs of which the file system does not say '
        'when it was last modified: a time at the start of the epoch is '
        'no age, and the session of such a file stays', () {
      final unknown = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

      final removed = _toRemove(
        store: {
          's-unknown.json': unknown,
          's-unknown.json.lock': unknown,
          's-partly.json': _old,
          's-partly.json.lock': unknown,
          's-over.json': _old,
        },
        reports: {'gate-changed-s-unknown.txt': _old},
      );

      expect(removed.keys, ['s-over']);
    });

    test('are those whose files were all last modified longer ago than '
        'the retention period: the state, its lock, its marks and the full '
        'reports of every scope', () {
      final removed = _toRemove(
        store: {
          's-old.json': _old,
          's-old.json.lock': _old,
          's-young.json': _young,
          's-young.json.lock': _young,
        },
        reports: {
          'gate-changed-s-old.txt': _old,
          'gate-project-s-old.txt': _old,
          'gate-paths-s-old.txt': _old,
          'gate-changed-s-young.txt': _young,
        },
        marks: {
          's-old.123.mark': _old,
          's-old.456.mark.789.new': _old,
          's-young.123.mark': _young,
        },
      );

      expect(removed, {
        's-old': {
          'store': ['s-old.json', 's-old.json.lock'],
          'marks': ['s-old.123.mark', 's-old.456.mark.789.new'],
          'reports': [
            'gate-changed-s-old.txt',
            'gate-paths-s-old.txt',
            'gate-project-s-old.txt',
          ],
        },
      });
    });

    test('are as young as their mark: a session whose mark is young is '
        'kept whole, and a mark without its state goes when it is old', () {
      final removed = _toRemove(
        store: {'s-marked.json': _old, 's-marked.json.lock': _old},
        marks: {'s-marked.1.mark': _young, 's-mark-only.1.mark': _old},
      );

      expect(removed, {
        's-mark-only': {
          'marks': ['s-mark-only.1.mark'],
        },
      });
    });

    test('are none where there is nothing, and none while every session '
        'is young', () {
      expect(_toRemove(), isEmpty);
      expect(
        _toRemove(
          store: {'s-a.json': _young, 's-a.json.lock': _young},
          reports: {'gate-changed-s-a.txt': _young},
        ),
        isEmpty,
      );
    });

    test('are told by the name that stands for a session, also one that '
        'is a digest of its identifier', () {
      final removed = _toRemove(
        store: {'$_digest.json': _old, '$_digest.json.lock': _old},
        reports: {'gate-changed-$_digest.txt': _old},
      );

      expect(_digest, matches(RegExp(r'^h-[0-9a-f]{64}$')));
      expect(removed, {
        _digest: {
          'store': ['$_digest.json', '$_digest.json.lock'],
          'reports': ['gate-changed-$_digest.txt'],
        },
      });
    });

    test('never include the current session, however old its files '
        'are', () {
      final removed = _toRemove(
        judged: (current: 'A session/with spaces', retention: sessionRetention),
        store: {
          '$_digest.json': _old,
          '$_digest.json.lock': _old,
          's-other.json': _old,
        },
        reports: {'gate-changed-$_digest.txt': _old},
      );

      expect(removed.keys, ['s-other']);
    });

    test('are as young as the youngest of their files: a session whose '
        'state is old and whose report is young is kept whole, and so is '
        'one of which only the lock was touched', () {
      final removed = _toRemove(
        store: {
          's-reported.json': _old,
          's-reported.json.lock': _old,
          's-locked.json': _old,
          's-locked.json.lock': _young,
        },
        reports: {
          'gate-changed-s-reported.txt': _young,
          'gate-project-s-reported.txt': _old,
          'gate-changed-s-locked.txt': _old,
        },
      );

      expect(removed, isEmpty);
    });

    test('are kept for 14 days after they were last written, to the '
        'moment, and go after that', () {
      const retention = Duration(days: 14);
      final removed = _toRemove(
        store: {
          's-at.json': _ago(retention),
          's-past.json': _ago(retention + const Duration(seconds: 1)),
          's-ahead.json': _now.add(const Duration(days: 400)),
        },
      );

      expect(removed.keys, ['s-past']);
    });

    test('go by the retention period they are given', () {
      final store = {'s-a.json': _ago(const Duration(days: 3))};

      expect(_toRemove(store: store), isEmpty);
      expect(
        _toRemove(
          store: store,
          judged: (
            current: 'the-current-one',
            retention: const Duration(days: 2),
          ),
        ).keys,
        ['s-a'],
      );
    });

    test('include what is left of a session without its state: a lock, a '
        'state that a write never put in place, a report', () {
      final removed = _toRemove(
        store: {
          's-lock-only.json.lock': _old,
          's-unfinished.json.4711.new': _old,
        },
        reports: {'gate-paths-s-report-only.txt': _old},
      );

      expect(removed, {
        's-lock-only': {
          'store': ['s-lock-only.json.lock'],
        },
        's-report-only': {
          'reports': ['gate-paths-s-report-only.txt'],
        },
        's-unfinished': {
          'store': ['s-unfinished.json.4711.new'],
        },
      });
    });

    test(
      "include no file that is none of assay's own by its name and its "
      'place: nothing of it is removed and nothing of it keeps a session',
      () {
        final removed = _toRemove(
          store: {
            's-a.json': _old,
            // None of these is a name the store gives a file.
            's-a.json.bak': _young,
            's-a.json.lock.old': _young,
            's-a.json.x1.new': _young,
            's-a.txt': _young,
            'S-A.json': _old,
            's-.json': _old,
            'h-abc.json': _old,
            'notes.json': _old,
            '.DS_Store': _old,
            // A report is no file of the store, and a state none of the
            // reports.
            'gate-changed-s-a.txt': _young,
          },
          reports: {
            'gate-changed-s-a.txt': _old,
            'gate-changed-s-a.txt.bak': _young,
            'gate-unknown-s-a.txt': _young,
            'gate-changed-s-a.md': _young,
            'report-changed-s-a.txt': _young,
            's-a.json': _young,
            // The reports of a judgement outside a session.
            'gate-changed.txt': _old,
            'gate-project.txt': _old,
            'gate-paths.txt': _old,
          },
        );

        expect(removed, {
          's-a': {
            'store': ['s-a.json'],
            'reports': ['gate-changed-s-a.txt'],
          },
        });
      },
    );

    test('come in the order of their names, whatever the order of the '
        'listings is', () {
      final removed = _toRemove(
        store: {'s-c.json': _old, 's-a.json': _old, 's-b.json.lock': _old},
        reports: {'gate-changed-s-b.txt': _old},
      );

      expect(removed.keys, ['s-a', 's-b', 's-c']);
    });
  });
}
