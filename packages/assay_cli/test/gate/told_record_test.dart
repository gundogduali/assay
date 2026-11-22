import 'package:assay_cli/assay_cli.dart';
import 'package:test/test.dart';

import '../support/throwaway_repository.dart';

void main() {
  group("the session's record of what the gate told the person", () {
    test('is empty for a session the person was told nothing in', () {
      final store = SessionStore(temporaryDirectory());

      final told = ToldRecord.of(store.read('session-1'));

      expect(told.firstSeenLate, isFalse);
      expect(told.afterEditFailures, 0);
      expect(told, ToldRecord.nothing);
    });

    test('is one entry of the per-session store, beside what else is kept '
        'for the session', () {
      final store = SessionStore(temporaryDirectory())
        ..update('session-1', DeliveredRecord(const ['delivered']).storedIn)
        ..update(
          'session-1',
          const ToldRecord(firstSeenLate: true, afterEditFailures: 2).storedIn,
        );

      final state = store.read('session-1');

      expect(state[ToldRecord.entry], {
        'firstSeenLate': true,
        'afterEditFailures': 2,
      });
      expect(
        ToldRecord.of(state),
        const ToldRecord(firstSeenLate: true, afterEditFailures: 2),
      );
      expect(DeliveredRecord.of(state).keys, {'delivered'});
    });

    test('only grows: what the person was told once is not taken back by '
        'a gate run that knew less', () {
      final store = SessionStore(temporaryDirectory())
        ..update(
          'session-1',
          const ToldRecord(firstSeenLate: true, afterEditFailures: 4).storedIn,
        )
        ..update('session-1', const ToldRecord(afterEditFailures: 1).storedIn);

      expect(
        ToldRecord.of(store.read('session-1')),
        const ToldRecord(firstSeenLate: true, afterEditFailures: 4),
      );
    });

    test('cannot be read from an entry that is no such record', () {
      final store = SessionStore(temporaryDirectory());
      for (final (index, value) in <Object?>[
        'told',
        {'firstSeenLate': 'yes', 'afterEditFailures': 0},
        {'firstSeenLate': true},
      ].indexed) {
        store.update(
          'session-$index',
          (state) => state.withEntry(ToldRecord.entry, value),
        );

        expect(
          () => ToldRecord.of(store.read('session-$index')),
          throwsA(isA<SessionStoreException>()),
          reason: '$value',
        );
      }
    });
  });
}
