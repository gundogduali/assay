import 'dart:io';

import 'package:assay_agent/assay_agent.dart';
import 'package:test/test.dart';

import '../support/files.dart';

final _first = DateTime.utc(2026, 11, 22, 10);
final _later = DateTime.utc(2026, 11, 22, 11, 30);

void main() {
  group('the log of the hooks', () {
    test('holds one line for each failure, with the time and the name of '
        'the hook, under `.dart_tool/assay_agent/`', () {
      final root = temporaryDirectory();

      HookLog(
        root,
        now: () => _first,
      ).add(HookLog.afterEdit, 'The hook input\n  is not JSON');
      HookLog(root, now: () => _later).add(HookLog.sessionStart, 'It failed.');

      expect(HookLog.path, '.dart_tool/assay_agent/hooks.log');
      expect(
        File(
          pathIn(root, '.dart_tool/assay_agent/hooks.log'),
        ).readAsLinesSync(),
        [
          '2026-11-22T10:00:00.000Z after-edit: The hook input is not JSON',
          '2026-11-22T11:30:00.000Z session-start: It failed.',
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

    test('is cut, once it has grown past its bound, to its newest lines, '
        'whole ones, as many as the length it is cut to holds', () {
      final root = temporaryDirectory();
      final file = File(pathIn(root, '.dart_tool/assay_agent/hooks.log'));
      String line(int number) =>
          '2026-11-22T10:00:00.000Z after-edit: Failure $number of the '
          'hook, ${'with a text as long as a failure has ' * 4}.\n';
      const lines = 2000;
      writeFile(
        root,
        HookLog.path,
        [for (var number = 0; number < lines; number++) line(number)].join(),
      );
      final grown = file.lengthSync();

      HookLog(root).trim();

      final kept = file.readAsStringSync();
      final first = lines - 'Failure '.allMatches(kept).length;
      expect(grown, greaterThan(HookLog.maximumLength));
      expect(HookLog.trimmedLength, lessThan(HookLog.maximumLength));
      expect(kept.length, lessThanOrEqualTo(HookLog.trimmedLength));
      expect(
        kept.length + line(first - 1).length,
        greaterThan(HookLog.trimmedLength),
        reason: 'One more line would not have been held.',
      );
      expect(kept, startsWith(line(first)));
      expect(kept, endsWith(line(lines - 1)));
      expect(
        HookLog(root).failuresOf(HookLog.afterEdit, since: _first),
        lines - first,
      );
      expect(file.parent.listSync(), hasLength(1));
    });

    test('is left as it is, byte for byte, while it is within its bound, '
        'and is not made where there is none', () {
      final none = temporaryDirectory();
      final within = temporaryDirectory();
      const line = '2026-11-22T10:00:00.000Z after-edit: One failure.\n';
      final text = line * (HookLog.maximumLength ~/ line.length);
      writeFile(within, HookLog.path, text);
      final file = File(pathIn(within, '.dart_tool/assay_agent/hooks.log'))
        ..setLastModifiedSync(DateTime.utc(2020));

      HookLog(none).trim();
      HookLog(within).trim();

      expect(text.length, greaterThan(HookLog.trimmedLength));
      expect(Directory(none).listSync(), isEmpty);
      expect(file.readAsStringSync(), text);
      expect(file.lastModifiedSync().toUtc(), DateTime.utc(2020));
    });

    test('is added to after it was cut as before', () {
      final root = temporaryDirectory();
      writeFile(root, HookLog.path, 'x' * (HookLog.maximumLength + 1));

      HookLog(root).trim();
      HookLog(root, now: () => _later).add(HookLog.sessionStart, 'It failed.');

      expect(
        File(
          pathIn(root, '.dart_tool/assay_agent/hooks.log'),
        ).readAsLinesSync(),
        ['2026-11-22T11:30:00.000Z session-start: It failed.'],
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
        'yesterday after-edit: no time\n'
        '2026-11-22T10:00:00.000Z after-edit: One failure.\n',
      );

      expect(HookLog(none).failuresOf(HookLog.afterEdit, since: _first), 0);
      expect(HookLog(other).failuresOf(HookLog.afterEdit, since: _first), 1);
    });
  });
}
