@Tags(['processes'])
library;

import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/compiled_programs.dart';
import '../support/fake_marker.dart';
import '../support/files.dart';

final _first = DateTime.utc(2026, 11, 22, 10);
final _later = DateTime.utc(2026, 11, 22, 11, 30);

/// Records that the session [session] of the project at [root] is observed
/// at [at] by the hook [by], the one at session start unless given, with a
/// marker of its own.
Future<SessionObservation> _observe(
  String root,
  String session,
  DateTime at, {
  SessionObserver by = SessionObserver.sessionStart,
}) => _observeWith(root, session, _means(FakeMarker(), at), by: by);

/// Records that the session [session] of the project at [root] is observed
/// by the hook [by], the one at session start unless given, with [means].
Future<SessionObservation> _observeWith(
  String root,
  String session,
  ObservationMeans means, {
  SessionObserver by = SessionObserver.sessionStart,
}) => observeSession(projectRoot: root, session: session, by: by, means: means);

/// The means of an observation at [at] with [marker] taking the mark, with
/// the results of the cross-file checks where [crossFile] says so.
ObservationMeans _means(
  FakeMarker marker,
  DateTime at, {
  bool crossFile = false,
}) => ObservationMeans(marker: marker, crossFile: crossFile, now: () => at);

/// What is known of [observation] in these tests: the time, the hook and
/// the mark.
(DateTime, SessionObserver?, String?, bool?) _known(
  SessionObservation? observation,
) => (
  observation?.firstObserved ?? DateTime.utc(0),
  observation?.firstObservedBy,
  observation?.mark?.path,
  observation?.mark?.crossFile,
);

void main() {
  final programs = CompiledPrograms();

  group('observing a session', () {
    test('records when it was first observed, and the mark of the project '
        'that the marker took then into a mark file of the session', () async {
      final root = temporaryDirectory();
      final marker = FakeMarker(label: 'before the session');

      final observation = await _observeWith(
        root,
        'session-1',
        _means(marker, _first),
      );

      final mark = observation.mark;
      expect(observation.firstObserved, _first);
      expect(mark?.path, MarkFiles.pathOf('session-1'));
      expect(
        mark?.path,
        startsWith('.dart_tool/assay_agent/marks/s-session-1.'),
      );
      expect(mark?.crossFile, isFalse);
      expect(marker.calls, [
        (out: pathIn(root, MarkFiles.pathOf('session-1')), crossFile: false),
      ]);
      expect(FakeMarker.read(pathIn(root, mark?.path ?? '')), {
        'label': 'before the session',
        'crossFile': false,
      });
      expect(
        _known(SessionObservation.of(SessionStore(root).read('session-1'))),
        _known(observation),
      );
    });

    test('does nothing on a later call: the first time and the first mark '
        'stay, and no mark is taken again', () async {
      final root = temporaryDirectory();
      final first = await _observe(root, 'session-1', _first);
      final stored = pathIn(root, '${SessionStore.directory}/s-session-1.json');
      // A time long ago, so that a file written again is told from it.
      final file = File(stored)..setLastModifiedSync(DateTime.utc(2020));
      final written = (file.lastModifiedSync(), file.readAsStringSync());
      final files = filesBelow(root);
      final marker = FakeMarker(label: 'later');

      final again = await _observeWith(
        root,
        'session-1',
        _means(marker, _later),
        by: SessionObserver.turnEnd,
      );

      expect(_known(again), _known(first));
      expect(again.firstObserved, _first);
      expect(marker.calls, isEmpty);
      expect((file.lastModifiedSync(), file.readAsStringSync()), written);
      expect(filesBelow(root), files);
    });

    test('records which hook first observed it, and keeps that when '
        'another hook observes it later', () async {
      final root = temporaryDirectory();

      for (final hook in SessionObserver.values) {
        final session = 'seen-by-${hook.name.toLowerCase()}';
        final first = await _observe(root, session, _first, by: hook);
        final again = await _observe(
          root,
          session,
          _later,
          by: SessionObserver.turnEnd,
        );

        expect(first.firstObservedBy, hook);
        expect(again.firstObservedBy, hook);
        expect(
          SessionStore(root).read(session)[SessionObservation.observerEntry],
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
        'see it first after it has done work', () async {
      final root = temporaryDirectory();

      final fromTheStart = {
        for (final hook in SessionObserver.values)
          hook: (await _observe(
            root,
            hook.name.toLowerCase(),
            _first,
            by: hook,
          )).fromItsStart,
      };

      expect(fromTheStart, {
        SessionObserver.sessionStart: isTrue,
        SessionObserver.sessionContinued: isFalse,
        SessionObserver.afterEdit: isFalse,
        SessionObserver.turnEnd: isFalse,
      });
    });

    test('keeps its entries in the per-session store, with what else is '
        'kept for the session, and writes nowhere else than there and to '
        'the mark file', () async {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      final store = SessionStore(root)
        ..update('session-1', (state) => state.withEntry('delivered', ['x']));

      final observation = await _observe(root, 'session-1', _first);

      final state = store.read('session-1');
      expect(state[SessionObservation.entry], '2026-11-22T10:00:00.000Z');
      expect(state[SessionObservation.markEntry], {
        'path': observation.mark?.path,
        'crossFile': false,
      });
      expect(state['delivered'], ['x']);
      expect(filesBelow(root), [
        '${observation.mark?.path}',
        '${SessionStore.directory}/s-session-1.json',
        '${SessionStore.directory}/s-session-1.json.lock',
        'lib/a.dart',
      ]);
    });

    test('keeps the mark of each session apart', () async {
      final root = temporaryDirectory();

      final first = await _observeWith(
        root,
        'session-1',
        _means(FakeMarker(label: 'first'), _first),
      );
      final second = await _observeWith(
        root,
        'session-2',
        _means(FakeMarker(label: 'second'), _later),
      );

      expect(first.mark?.path, isNot(second.mark?.path));
      expect(
        FakeMarker.read(pathIn(root, first.mark?.path ?? ''))['label'],
        'first',
      );
      expect(
        FakeMarker.read(pathIn(root, second.mark?.path ?? ''))['label'],
        'second',
      );
    });

    test('records nothing, and leaves no mark file, where no mark is '
        'taken', () async {
      final root = temporaryDirectory();
      final marker = FakeMarker(
        failure: const MarkFailure('assay could not run'),
      );

      await expectLater(
        _observeWith(root, 'session-1', _means(marker, _first)),
        throwsA(
          isA<MarkFailure>().having(
            (failure) => failure.message,
            'message',
            'assay could not run',
          ),
        ),
      );

      expect(marker.calls, hasLength(1));
      expect(SessionStore(root).read('session-1').isEmpty, isTrue);
      expect(filesBelow(root), isEmpty);
    });

    test('is the same moment, with the same mark, for every command that '
        'observes the session at the same time, and the marks the others '
        'took are removed', () async {
      final root = temporaryDirectory();
      final signals = temporaryDirectory();
      const observers = 4;
      String ready(int observer) => joinPath([signals, 'ready-$observer']);
      final go = joinPath([signals, 'go']);

      final observerProgram = await programs.kernelOf(
        'test/support/session_observer.dart',
      );
      var running = observers;
      final runs = Future.wait([
        for (var observer = 0; observer < observers; observer++)
          Process.run(Platform.resolvedExecutable, [
            observerProgram,
            root,
            'session-1',
            _first.add(Duration(minutes: observer)).toIso8601String(),
            ready(observer),
            go,
          ], workingDirectory: packageRoot()).whenComplete(() => running--),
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
        SessionStore(root).read('session-1'),
      );
      final mark = stored?.mark?.path ?? '';
      expect(said, {'${stored?.firstObserved.toIso8601String()} $mark'});
      expect(
        FakeMarker.read(pathIn(root, mark))['label'],
        stored?.firstObserved.toIso8601String(),
      );
      expect(
        filesBelow(root).where((file) => file.startsWith(MarkFiles.directory)),
        [mark],
      );
    });
  });

  group('observing a session with the results of the cross-file checks', () {
    test('asks the marker for them where it observes the session first, '
        'and records that the mark holds them', () async {
      final root = temporaryDirectory();
      final marker = FakeMarker();

      final observation = await _observeWith(
        root,
        'session-1',
        _means(marker, _first, crossFile: true),
        by: SessionObserver.afterEdit,
      );

      final state = SessionStore(root).read('session-1');
      expect([for (final call in marker.calls) call.crossFile], [true]);
      expect(observation.mark?.crossFile, isTrue);
      expect(observation.firstObservedBy, SessionObserver.afterEdit);
      expect(_known(SessionObservation.of(state)), _known(observation));
      expect(FakeMarker.read(pathIn(root, observation.mark?.path ?? '')), {
        'label': 'a mark',
        'crossFile': true,
      });
    });

    test('asks for nothing, and changes nothing, where the session was '
        'observed already', () async {
      final root = temporaryDirectory();
      final first = await _observe(root, 'session-1', _first);
      final marker = FakeMarker();

      final again = await _observeWith(
        root,
        'session-1',
        _means(marker, _later, crossFile: true),
      );

      expect(marker.calls, isEmpty);
      expect(_known(again), _known(first));
      expect(again.mark?.crossFile, isFalse);
    });

    test('is how the gate at turn end observes a session it sees '
        'first', () {
      final marker = FakeMarker();

      final means = ObservedSession.meansAtTurnEnd(marker, now: () => _first);

      expect(means.marker, same(marker));
      expect(means.crossFile, isTrue);
      expect(means.now(), _first);
    });
  });

  group('a session that was never observed', () {
    test('has no observation and no mark', () {
      final state = SessionStore(temporaryDirectory()).read('session-1');

      expect(SessionObservation.of(state), isNull);
      expect(SessionLedger.of(state).mark, isNull);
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
        'again since', () async {
      final root = temporaryDirectory();
      await _observe(root, 'session-b', _first);
      await _observe(root, 'session-a', _later);
      // Seen again, and first observed when it was.
      await _observe(root, 'session-b', _later.add(const Duration(hours: 1)));

      expect(mostRecentlyObservedSession(root), 'session-a');
      expect(knownSessions(root), ['session-a', 'session-b']);
    });

    test('is one and the same of two sessions first observed at the same '
        'moment', () async {
      final root = temporaryDirectory();
      await _observe(root, 'session-a', _first);
      await _observe(root, 'session-b', _first);

      expect(mostRecentlyObservedSession(root), 'session-b');
    });
  });

  group('what the per-session store holds of an observation', () {
    test('need not say which hook first observed the session, nor hold a '
        'mark: it is then not known to have been observed from its '
        'start', () {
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
      expect(observation?.mark, isNull);
      expect(observation?.fromItsStart, isFalse);
    });

    test('cannot be read from entries that are no time, no hook and no '
        'mark of a session, nor from a mark outside the directory of the '
        'marks', () {
      final at = _first.toIso8601String();
      final store = SessionStore(temporaryDirectory());
      final broken = <String, SessionState Function(SessionState)>{
        'no-time': (state) => state.withEntry(SessionObservation.entry, 'x'),
        'no-text': (state) => state.withEntry(SessionObservation.entry, 7),
        'no-hook': (state) => state
            .withEntry(SessionObservation.entry, at)
            .withEntry(SessionObservation.observerEntry, 'a hook'),
        'no-mark': (state) => state
            .withEntry(SessionObservation.entry, at)
            .withEntry(SessionObservation.markEntry, 'a mark'),
        'no-flag': (state) =>
            state.withEntry(SessionObservation.entry, at).withEntry(
              SessionObservation.markEntry,
              {'path': MarkFiles.pathOf('no-flag')},
            ),
        'outside': (state) =>
            state.withEntry(SessionObservation.entry, at).withEntry(
              SessionObservation.markEntry,
              {'path': '../s-outside.1.mark', 'crossFile': false},
            ),
        'beside': (state) => state
            .withEntry(SessionObservation.entry, at)
            .withEntry(SessionObservation.markEntry, {
              'path': '${MarkFiles.directory}/../s-beside.1.mark',
              'crossFile': false,
            }),
      };

      for (final MapEntry(key: session, value: change) in broken.entries) {
        store.update(session, change);
        expect(
          () => SessionObservation.of(store.read(session)),
          throwsA(isA<SessionStoreException>()),
          reason: 'the session `$session`',
        );
      }
    });
  });
}
