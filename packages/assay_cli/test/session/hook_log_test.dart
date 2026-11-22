import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/throwaway_repository.dart';

final _first = DateTime.utc(2026, 11, 22, 10);
final _later = DateTime.utc(2026, 11, 22, 11, 30);

void main() {
  group('the log of the hooks', () {
    test('holds one line for each failure, with the time and the command '
        'of the hook, under `.dart_tool/assay/`', () {
      final root = temporaryDirectory();

      HookLog(
        root,
        now: () => _first,
      ).add(HookLog.afterEdit, 'The hook input\n  is not JSON');
      HookLog(root, now: () => _later).add(HookLog.sessionStart, 'It failed.');

      expect(HookLog.path, '.dart_tool/assay/ledger.log');
      expect(
        File(
          p.join(root, '.dart_tool', 'assay', 'ledger.log'),
        ).readAsLinesSync(),
        [
          '2026-11-22T10:00:00.000Z ledger record: The hook input is not JSON',
          '2026-11-22T11:30:00.000Z session start: It failed.',
        ],
      );
    });

    test('counts the failures of one hook from a moment on', () {
      final root = temporaryDirectory();
      HookLog(root, now: () => _first)
        ..add(HookLog.afterEdit, 'Before the session.')
        ..add(HookLog.sessionStart, 'Of another hook.');
      HookLog(root, now: () => _later)
        ..add(HookLog.afterEdit, 'In the session.')
        ..add(HookLog.afterEdit, 'In the session, again.')
        ..add(HookLog.sessionStart, 'Of another hook.');
      final log = HookLog(root);

      expect(log.failuresOf(HookLog.afterEdit, since: _first), 3);
      expect(log.failuresOf(HookLog.afterEdit, since: _later), 2);
      expect(log.failuresOf(HookLog.sessionStart, since: _later), 1);
      expect(
        log.failuresOf(
          HookLog.afterEdit,
          since: _later.add(const Duration(seconds: 1)),
        ),
        0,
      );
    });

    test('counts nothing where there is no log, and passes over a line '
        'that is none of its own', () {
      final none = temporaryDirectory();
      final other = temporaryDirectory();
      writeFile(
        other,
        HookLog.path,
        'not a line of the log\n'
        '\n'
        'yesterday ledger record: no time\n'
        '2026-11-22T10:00:00.000Z ledger record: One failure.\n',
      );

      expect(HookLog(none).failuresOf(HookLog.afterEdit, since: _first), 0);
      expect(HookLog(other).failuresOf(HookLog.afterEdit, since: _first), 1);
    });
  });
}
