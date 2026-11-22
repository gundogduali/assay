import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/baselines.dart';
import '../support/configuration_marks.dart';
import '../support/throwaway_repository.dart';

final _first = DateTime.utc(2026, 11, 22, 10);
final _later = DateTime.utc(2026, 11, 22, 11, 30);

/// A baseline of two entries under one growth record.
final _baseline = Baseline(
  growth: [
    BaselineGrowthRecord(seq: 1, at: DateTime.utc(2026, 11, 20, 12), added: 2),
  ],
  entries: [
    entryOf(file: 'lib/a.dart').stampedWith(1),
    entryOf(file: 'lib/b.dart').stampedWith(1),
  ],
);

/// Records that the session `session-1` of the project at [root] is
/// observed at [at], and returns what the per-session store then keeps of
/// the baseline mark.
BaselineMark? _markAfterObserving(
  String root,
  DateTime at, {
  void Function(BaselineException)? onUnreadableBaseline,
}) {
  observeSession(
    projectRoot: root,
    session: 'session-1',
    by: SessionObserver.sessionStart,
    means: ObservationMeans(
      configurationMark: markOf(root),
      now: () => at,
      git: hermeticGit,
      onUnreadableBaseline: onUnreadableBaseline,
    ),
  );
  return BaselineMark.of(SessionStore(root).read('session-1'));
}

void main() {
  group('the baseline mark of a session', () {
    test('is the baseline as it was when the session was first observed: '
        'its fingerprints and its last growth record are read from it', () {
      final root = temporaryDirectory();
      writeFile(root, Baseline.fileName, _baseline.toText());

      final mark = _markAfterObserving(root, _first);

      expect(mark?.before, BeforeText(_baseline.toText()));
      final marked = Baseline.parse(switch (mark?.before) {
        BeforeText(:final text) => text,
        final other => fail('Not the text of a baseline: $other'),
      });
      expect(marked.fingerprints, _baseline.fingerprints);
      expect(marked.lastGrowthRecord?.seq, 1);
      expect(marked.lastGrowthRecord?.added, 2);
    });

    test('is taken once and never updated, whatever the baseline grows by '
        'afterwards', () {
      final root = temporaryDirectory();
      writeFile(root, Baseline.fileName, _baseline.toText());
      _markAfterObserving(root, _first);
      final grown = _baseline.adding([
        fingerprintOf(file: 'lib/c.dart'),
      ], at: _later);
      writeFile(root, Baseline.fileName, grown.toText());

      final mark = _markAfterObserving(root, _later);

      expect(mark?.before, BeforeText(_baseline.toText()));
    });

    test('says that there was no baseline, in a project without a baseline '
        'file, also when one is created afterwards', () {
      final root = temporaryDirectory();

      final mark = _markAfterObserving(root, _first);
      writeFile(root, Baseline.fileName, _baseline.toText());

      expect(mark?.before, const NoBeforeState());
      expect(_markAfterObserving(root, _later)?.before, const NoBeforeState());
    });

    test('says that the baseline is not known when the baseline file '
        'cannot be read; the session is observed all the same, and the '
        'caller is told why once', () {
      final root = temporaryDirectory();
      writeFile(root, Baseline.fileName, 'not a baseline');
      final told = <String>[];

      final mark = _markAfterObserving(
        root,
        _first,
        onUnreadableBaseline: (failure) => told.add(failure.message),
      );
      _markAfterObserving(
        root,
        _later,
        onUnreadableBaseline: (failure) => told.add(failure.message),
      );

      expect(mark?.before, const UnknownBeforeState());
      expect(
        SessionObservation.of(
          SessionStore(root).read('session-1'),
        )?.firstObserved,
        _first,
      );
      expect(told, [startsWith('The baseline file cannot be read: ')]);
    });

    test('is taken in a repository as well, beside the session base', () {
      final repository = ThrowawayRepository.create()
        ..write(Baseline.fileName, _baseline.toText());
      final checkedOut = repository.commit();

      final mark = _markAfterObserving(repository.root, _first);

      expect(mark?.before, BeforeText(_baseline.toText()));
      expect(
        SessionBase.of(SessionStore(repository.root).read('session-1')),
        SessionBase.commit(checkedOut),
      );
    });

    test('is not there for a session that was never observed', () {
      final state = SessionStore(temporaryDirectory()).read('session-1');

      expect(BaselineMark.of(state), isNull);
    });

    test('cannot be read from an entry that is no baseline mark', () {
      final store = SessionStore(temporaryDirectory())
        ..update(
          'no-mark',
          (state) => state.withEntry(BaselineMark.entry, 'a baseline'),
        )
        ..update(
          'no-text',
          (state) => state.withEntry(BaselineMark.entry, {'baseline': 'held'}),
        );

      for (final session in ['no-mark', 'no-text']) {
        expect(
          () => BaselineMark.of(store.read(session)),
          throwsA(isA<SessionStoreException>()),
          reason: 'the session `$session`',
        );
      }
    });
  });
}
