@Tags(['processes'])
library;

import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/configuration_marks.dart';
import '../support/fixtures.dart';
import '../support/throwaway_repository.dart';

final _first = DateTime.utc(2026, 11, 22, 10);
final _later = DateTime.utc(2026, 11, 22, 11, 30);

/// Records that the session [session] of the project at [root] is observed
/// at [at] by the hook [by]: the one at session start unless given.
SessionObservation _observe(
  String root,
  String session,
  DateTime at, {
  SessionObserver by = SessionObserver.sessionStart,
}) => observeSession(
  projectRoot: root,
  session: session,
  by: by,
  means: ObservationMeans(
    configurationMark: markOf(root),
    now: () => at,
    git: hermeticGit,
  ),
);

/// Every file below [root] outside the repository's own directory, by its
/// path relative to [root] with forward slashes.
List<String> _filesBelow(String root) => [
  for (final entity in Directory(root).listSync(recursive: true))
    if (entity is File)
      p.posix.joinAll(p.split(p.relative(entity.path, from: root))),
].where((file) => !file.startsWith('.git/')).toList()..sort();

void main() {
  final programs = CompiledPrograms();

  group('observing a session', () {
    test('records when it was first observed and, in a repository, the '
        'session base: the commit that is checked out', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int a = 1;\n');
      final checkedOut = repository.commit();

      final observation = _observe(repository.root, 'session-1', _first);

      expect(observation.firstObserved, _first);
      expect(observation.base, SessionBase.commit(checkedOut));
      expect(
        SessionObservation.of(SessionStore(repository.root).read('session-1')),
        observation,
      );
    });

    test('does nothing on a later call: the first time and the first '
        'session base stay', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int before = 1;\n');
      final checkedOut = repository.commit();
      final first = _observe(repository.root, 'session-1', _first);
      final stored = _filesBelow(
        repository.root,
      ).singleWhere((file) => file.endsWith('.json'));
      // A time long ago, so that a file written again is told from it.
      final file = File(p.join(repository.root, stored))
        ..setLastModifiedSync(DateTime.utc(2020));
      final written = (file.lastModifiedSync(), file.readAsStringSync());
      repository
        ..write('lib/a.dart', 'int after = 2;\n')
        ..commit('A commit of the agent');

      final again = _observe(repository.root, 'session-1', _later);

      expect(again, first);
      expect(again.firstObserved, _first);
      expect(again.base, SessionBase.commit(checkedOut));
      expect((file.lastModifiedSync(), file.readAsStringSync()), written);
    });

    test('records which hook first observed it, and keeps that when '
        'another hook observes it later', () {
      final root = temporaryDirectory();

      for (final hook in SessionObserver.values) {
        final first = _observe(root, 'seen-by-${hook.name}', _first, by: hook);
        final again = _observe(
          root,
          'seen-by-${hook.name}',
          _later,
          by: SessionObserver.turnEnd,
        );

        expect(first.firstObservedBy, hook);
        expect(again.firstObservedBy, hook);
        expect(
          SessionStore(
            root,
          ).read('seen-by-${hook.name}')[SessionObservation.observerEntry],
          hook.key,
        );
      }
      expect(
        [for (final hook in SessionObserver.values) hook.key],
        ['session-start', 'session-continued', 'after-edit', 'turn-end'],
      );
    });

    test('was observed from its start only when the hook at session start '
        'first observed it as a session that opens: every other hook can '
        'see it first after it has done work', () {
      final root = temporaryDirectory();

      final fromTheStart = {
        for (final hook in SessionObserver.values)
          hook: _observe(root, hook.name, _first, by: hook).fromItsStart,
      };

      expect(fromTheStart, {
        SessionObserver.sessionStart: isTrue,
        SessionObserver.sessionContinued: isFalse,
        SessionObserver.afterEdit: isFalse,
        SessionObserver.turnEnd: isFalse,
      });
    });

    test('records no session base for a project in no repository', () {
      final root = temporaryDirectory();

      final observation = _observe(root, 'session-1', _first);

      expect(observation.firstObserved, _first);
      expect(observation.base, isNull);
      final state = SessionStore(root).read('session-1');
      expect(SessionObservation.of(state), observation);
      expect(SessionBase.of(state), isNull);
    });

    test('records, in a repository with no commit yet, that nothing '
        'existed before', () {
      final repository = ThrowawayRepository.create();

      final observation = _observe(repository.root, 'session-1', _first);
      repository
        ..write('lib/a.dart', 'int a = 1;\n')
        ..commit('A commit of the agent');

      expect(observation.base, const SessionBase.noCommit());
      expect(
        _observe(repository.root, 'session-1', _later).base,
        const SessionBase.noCommit(),
      );
    });

    test('keeps its entries in the per-session store, with what else is '
        'kept for the session, and writes nowhere else', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int a = 1;\n');
      final checkedOut = repository.commit();
      final store = SessionStore(repository.root)
        ..update('session-1', DeliveredRecord(const ['delivered']).storedIn);

      _observe(repository.root, 'session-1', _first);

      final state = store.read('session-1');
      expect(state[SessionObservation.entry], '2026-11-22T10:00:00.000Z');
      expect(state[SessionBase.entry], {'commit': checkedOut});
      expect(DeliveredRecord.of(state).keys, {'delivered'});
      expect(_filesBelow(repository.root), [
        '${SessionStore.directory}/s-session-1.json',
        '${SessionStore.directory}/s-session-1.json.lock',
        'lib/a.dart',
      ]);
      expect(repository.currentCommit, checkedOut);
    });

    test('keeps the session base of each session apart', () {
      final repository = ThrowawayRepository.create();
      final first = repository.commit('The first commit');
      _observe(repository.root, 'session-1', _first);
      final second = repository.commit('The second commit');
      _observe(repository.root, 'session-2', _later);

      final store = SessionStore(repository.root);
      expect(
        SessionBase.of(store.read('session-1')),
        SessionBase.commit(first),
      );
      expect(
        SessionBase.of(store.read('session-2')),
        SessionBase.commit(second),
      );
    });

    test('is the same moment for every command that observes the session '
        'at the same time', () async {
      final repository = ThrowawayRepository.create()..commit();
      final signals = temporaryDirectory();
      const observers = 4;
      String ready(int observer) => p.join(signals, 'ready-$observer');
      final go = p.join(signals, 'go');

      final observerProgram = await programs.kernelOf(
        'test/support/session_observer.dart',
      );
      var running = observers;
      final runs = Future.wait([
        for (var observer = 0; observer < observers; observer++)
          Process.run(
            Platform.resolvedExecutable,
            [
              observerProgram,
              repository.root,
              'session-1',
              _first.add(Duration(minutes: observer)).toIso8601String(),
              ready(observer),
              go,
            ],
            workingDirectory: packageRoot(),
            environment: hermeticEnvironment,
            includeParentEnvironment: false,
          ).whenComplete(() => running--),
      ]);
      // The observers start together, once each of them runs.
      bool allReady() => [
        for (var observer = 0; observer < observers; observer++)
          File(ready(observer)).existsSync(),
      ].every((isReady) => isReady);
      while (running == observers && !allReady()) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      File(go).createSync();
      final said = <String>{};
      for (final run in await runs) {
        expect(run.exitCode, 0, reason: '${run.stderr}');
        said.add('${run.stdout}'.trim());
      }

      final stored = SessionObservation.of(
        SessionStore(repository.root).read('session-1'),
      );
      expect(said, {stored?.firstObserved.toIso8601String()});
    });
  });

  group('observing a session with its cross-file mark', () {
    final standing = CrossFileMark(['a' * 64, 'b' * 64]);

    Future<SessionObservation> observeMarked(
      String root,
      DateTime at, {
      required void Function() onTaken,
    }) => observeSessionWithCrossFileMark(
      projectRoot: root,
      session: 'session-1',
      by: SessionObserver.afterEdit,
      means: ObservationMeans(
        configurationMark: markOf(root),
        takeCrossFileMark: () async {
          onTaken();
          return standing;
        },
        now: () => at,
        git: hermeticGit,
      ),
    );

    test('takes the mark where it observes the session first, and records '
        'it in the same write as the rest', () async {
      final root = temporaryDirectory();
      var taken = 0;

      final observation = await observeMarked(
        root,
        _first,
        onTaken: () => taken++,
      );

      final state = SessionStore(root).read('session-1');
      expect(taken, 1);
      expect(SessionObservation.of(state), observation);
      expect(observation.firstObservedBy, SessionObserver.afterEdit);
      expect(CrossFileMark.of(state), standing);
      expect(state[CrossFileMark.entry], ['a' * 64, 'b' * 64]);
    });

    test('takes no mark, and changes nothing, where the session was observed '
        'already', () async {
      final root = temporaryDirectory();
      final first = _observe(root, 'session-1', _first);
      var taken = 0;

      final again = await observeMarked(root, _later, onTaken: () => taken++);

      expect(taken, 0);
      expect(again, first);
      expect(
        CrossFileMark.of(SessionStore(root).read('session-1')),
        CrossFileMark.empty,
      );
    });

    test('is a mark of nothing in a state that holds none, and no mark in '
        'one whose entry is no list of fingerprints', () {
      final store = SessionStore(temporaryDirectory())
        ..update('none', (state) => state)
        ..update(
          'broken',
          (state) => state.withEntry(CrossFileMark.entry, 'a fingerprint'),
        );

      expect(CrossFileMark.of(store.read('none')), CrossFileMark.empty);
      expect(
        () => CrossFileMark.of(store.read('broken')),
        throwsA(isA<SessionStoreException>()),
      );
    });
  });

  group('a session that was never observed', () {
    test('has no observation and no recorded session base', () {
      final repository = ThrowawayRepository.create()..commit();

      final state = SessionStore(repository.root).read('session-1');

      expect(SessionObservation.of(state), isNull);
      expect(SessionBase.of(state), isNull);
    });
  });

  group('the most recently observed session', () {
    test('is none in a project in which no session was observed', () {
      final root = temporaryDirectory();
      // A state that holds something else is not an observation.
      SessionStore(
        root,
      ).update('session-0', (state) => state.withEntry('x', 1));

      expect(mostRecentlyObservedSession(root), isNull);
    });

    test('is the one that was first observed last, whatever was observed '
        'again since', () {
      final root = temporaryDirectory();
      _observe(root, 'session-b', _first);
      _observe(root, 'session-a', _later);
      // Seen again, and first observed when it was.
      _observe(root, 'session-b', _later.add(const Duration(hours: 1)));

      expect(mostRecentlyObservedSession(root), 'session-a');
    });

    test('is one and the same of two sessions first observed at the same '
        'moment', () {
      final root = temporaryDirectory();
      _observe(root, 'session-a', _first);
      _observe(root, 'session-b', _first);

      expect(mostRecentlyObservedSession(root), 'session-b');
    });
  });

  group('the changed files of an observed session', () {
    test('count what the session committed after it was first observed', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', '.dart_tool/\n')
        ..write('lib/committed.dart', 'int before = 1;\n')
        ..write('lib/untouched.dart', 'int same = 1;\n')
        ..commit();
      _observe(repository.root, 'session-1', _first);
      repository
        ..write('lib/committed.dart', 'int after = 2;\n')
        ..commit('A commit of the agent')
        ..write('lib/new.dart', 'int created = 1;\n');

      // A later run of the gate, in the same session.
      final observation = _observe(repository.root, 'session-1', _later);
      final source = GitChangedFiles.of(
        repository.root,
        base: observation.base,
        git: hermeticGit,
      );

      expect(source?.changedFiles(), ['lib/committed.dart', 'lib/new.dart']);
      expect(
        source?.beforeStateOf('lib/committed.dart'),
        const BeforeText('int before = 1;\n'),
      );
    });
  });

  group('what the per-session store holds of an observation', () {
    test('need not say which hook first observed the session: it is then '
        'not known to have been observed from its start', () {
      final store = SessionStore(temporaryDirectory())
        ..update(
          'older',
          (state) => state.withEntry(
            SessionObservation.entry,
            _first.toIso8601String(),
          ),
        );

      final observation = SessionObservation.of(store.read('older'));

      expect(observation?.firstObserved, _first);
      expect(observation?.firstObservedBy, isNull);
      expect(observation?.fromItsStart, isFalse);
    });

    test('cannot be read from entries that are no time and no session '
        'base', () {
      final store = SessionStore(temporaryDirectory())
        ..update(
          'no-time',
          (state) => state.withEntry(SessionObservation.entry, 'yesterday'),
        )
        ..update(
          'no-text',
          (state) => state.withEntry(SessionObservation.entry, 7),
        )
        ..update(
          'no-base',
          (state) => state
              .withEntry(SessionObservation.entry, _first.toIso8601String())
              .withEntry(SessionBase.entry, 'a commit'),
        )
        ..update(
          'no-commit',
          (state) => state.withEntry(SessionBase.entry, {'commit': 7}),
        )
        ..update(
          'no-hook',
          (state) => state
              .withEntry(SessionObservation.entry, _first.toIso8601String())
              .withEntry(SessionObservation.observerEntry, 'a hook'),
        );

      for (final session in ['no-time', 'no-text', 'no-base', 'no-hook']) {
        expect(
          () => SessionObservation.of(store.read(session)),
          throwsA(isA<SessionStoreException>()),
          reason: 'the session `$session`',
        );
      }
      for (final session in ['no-base', 'no-commit']) {
        expect(
          () => SessionBase.of(store.read(session)),
          throwsA(isA<SessionStoreException>()),
          reason: 'the session `$session`',
        );
      }
    });
  });
}
