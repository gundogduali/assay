/// The file a snapshot is written to and read from, in temporary
/// directories.
library;

import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:assay_cli/src/snapshot/snapshot.dart';
import 'package:assay_cli/src/snapshot/snapshot_file.dart';
import 'package:assay_cli/src/snapshot/snapshot_json.dart';
import 'package:assay_cli/src/snapshot/snapshot_of_result.dart';
import 'package:assay_cli/src/snapshot/snapshot_place.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/gate_inputs.dart';
import '../support/json_values.dart';
import '../support/metric_reports.dart';
import '../support/throwaway_repository.dart';

/// A run on the day of the snapshot, at a commit of the branch `main`.
final _place = SnapshotPlace(
  at: DateTime.utc(2026, 11, 26, 10),
  commit: SnapshotCommit(
    id: '3f1c2ab4d5e6f708192a3b4c5d6e7f8091a2b3c4',
    committedAt: DateTime.utc(2026, 11, 26, 9, 58, 12),
    branch: 'main',
  ),
  versions: const SnapshotVersions(assay: '0.1.0', assayLints: '0.1.0'),
  package: 'gift_list',
);

/// The snapshot of the project judgement of the gate against a baseline.
final Snapshot _ofTheGate = snapshotOf(
  gateResultAgainstBaseline(ResultScope.project),
  _place,
);

/// The snapshot of a metric report with the line coverage and the
/// duplicated code, at no commit.
final Snapshot _ofMetrics = snapshotOf(
  metricReportResult(coverage: cartCoverage(), duplication: cartDuplication()),
  SnapshotPlace(
    at: DateTime.utc(2026, 11, 26, 10, 0, 7),
    versions: const SnapshotVersions(assay: '0.1.0'),
  ),
);

/// What is refused with a message that holds [text].
Matcher _refused(String text) => throwsA(
  isA<SnapshotFileException>().having(
    (failure) => failure.message,
    'message',
    contains(text),
  ),
);

void main() {
  group('A snapshot file', () {
    test('holds the record as one line of JSON with a line feed after it, '
        'in place of what it held, in the directories it creates, and '
        'reads back as it was written', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'snapshots', 'last.json');
      SnapshotFile(path).write(_ofMetrics);

      SnapshotFile(path).write(_ofTheGate);

      final text = File(path).readAsStringSync();
      expect(text, endsWith('}\n'));
      expect(const LineSplitter().convert(text), hasLength(1));
      expect(jsonDecode(text), snapshotJson(_ofTheGate));
      expect(
        snapshotJson(SnapshotFile(path).read().snapshots.single),
        snapshotJson(_ofTheGate),
      );
    });

    test('reads back every part of a record of metrics as it was written', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'metrics.json');

      SnapshotFile(path).write(_ofMetrics);

      expect(
        snapshotJson(SnapshotFile(path).read().snapshots.single),
        snapshotJson(_ofMetrics),
      );
    });

    test('in a directory, one there is or a path that ends with a '
        'separator, is named by the moment of the run, the commit and the '
        'command, or no-commit', () {
      final root = temporaryDirectory();
      final existing = p.join(root, 'existing');
      Directory(existing).createSync();

      expect(
        SnapshotFile.at(existing, _ofTheGate).path,
        p.join(existing, '20261126T100000Z-3f1c2ab4d5e6-gate.json'),
      );
      expect(
        SnapshotFile.at('${p.join(root, 'new')}/', _ofMetrics).path,
        p.join(root, 'new', '20261126T100007Z-no-commit-metrics.json'),
      );
      expect(
        SnapshotFile.at(p.join(root, 'record.json'), _ofTheGate).path,
        p.join(root, 'record.json'),
      );
    });

    test('cannot be written where a directory stands at its name, and '
        'nothing is left behind', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'record.json');
      Directory(path).createSync();

      expect(
        () => SnapshotFile(path).write(_ofTheGate),
        throwsA(isA<FileSystemException>()),
      );
      expect(Directory(root).listSync().map((file) => file.path), [path]);
    });

    test('of the name .jsonl holds a record a line, passes by an empty line '
        'and a field it does not know', () {
      final root = temporaryDirectory();
      final gate = {...snapshotJson(_ofTheGate), 'later': 'a field'};
      writeFile(
        root,
        'all.jsonl',
        '${jsonEncode(gate)}\n\n${jsonEncode(snapshotJson(_ofMetrics))}\n',
      );

      final read = SnapshotFile(p.join(root, 'all.jsonl')).read();

      expect(
        [for (final snapshot in read.snapshots) snapshotJson(snapshot)],
        [snapshotJson(_ofTheGate), snapshotJson(_ofMetrics)],
      );
      expect(read.refused, isEmpty);
    });

    test('is refused where it cannot be read and where it holds no record of '
        'a snapshot: its record is not JSON, of another schema or names '
        'none', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'record.json');
      final record = snapshotJson(_ofTheGate);
      void holding(Object? json) =>
          writeFile(root, 'record.json', jsonEncode(json));

      expect(() => SnapshotFile(path).read(), _refused('could not read'));
      writeFile(root, 'record.json', 'a record');
      expect(() => SnapshotFile(path).read(), _refused('it is not JSON'));
      holding({...record, 'schema': 'assay.result/3'});
      expect(
        () => SnapshotFile(path).read(),
        _refused('of the schema `assay.result/3`, not `assay.snapshot/1`'),
      );
      holding({...record}..remove('schema'));
      expect(() => SnapshotFile(path).read(), _refused('names no schema'));
    });

    test('gives apart, with why, a record of a newer version, one that lacks '
        'a field or holds one in another form, and a line of a .jsonl file '
        'that is no record, with its line', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'record.json');
      final record = snapshotJson(_ofTheGate);
      List<String> refusedIn(Object? json) {
        writeFile(root, 'record.json', jsonEncode(json));
        final read = SnapshotFile(path).read();
        expect(read.snapshots, isEmpty);
        return [for (final refusal in read.refused) refusal.message];
      }

      expect(refusedIn({...record, 'schema': 'assay.snapshot/2'}), [
        contains('of `assay.snapshot/2`, a newer version'),
      ]);
      expect(refusedIn({...record, 'command': 'check'}), [
        contains('the field `command` is missing or is not one of gate, '),
      ]);
      expect(
        refusedIn({
          ...record,
          'violations': {...jsonObject(record['violations'])}
            ..remove('blocking'),
        }),
        [contains('the field `violations.blocking` is missing')],
      );
      writeFile(root, 'all.jsonl', '${jsonEncode(record)}\n[]\n');
      final lines = SnapshotFile(p.join(root, 'all.jsonl')).read();
      expect(lines.snapshots, hasLength(1));
      expect(
        [for (final refusal in lines.refused) refusal.message],
        [contains('Line 2 of the file')],
      );
    });

    test('refuses a time without its zone, which would be read as the time '
        'of the machine that reads it, and reads one with its offset as the '
        'moment it names', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'record.json');
      final record = snapshotJson(_ofTheGate);

      writeFile(
        root,
        'record.json',
        jsonEncode({...record, 'at': '2026-11-26T10:00:00'}),
      );
      final zoneless = SnapshotFile(path).read();
      writeFile(
        root,
        'record.json',
        jsonEncode({...record, 'at': '2026-11-26T13:00:00+03:00'}),
      );
      final offset = SnapshotFile(path).read();

      expect(zoneless.snapshots, isEmpty);
      expect(
        [for (final refusal in zoneless.refused) refusal.message],
        [contains('the field `at` is missing or is not a time with its zone')],
      );
      expect(offset.snapshots.single.place.at, DateTime.utc(2026, 11, 26, 10));
    });

    test('says which refused record is of a newer version, and of which', () {
      final root = temporaryDirectory();
      final record = snapshotJson(_ofTheGate);
      writeFile(
        root,
        'all.jsonl',
        '${jsonEncode({...record, 'schema': 'assay.snapshot/2'})}\n'
            '${jsonEncode({...record, 'command': 'check'})}\n',
      );

      final read = SnapshotFile(p.join(root, 'all.jsonl')).read();

      expect(
        [for (final refusal in read.refused) refusal.newerSchema],
        ['assay.snapshot/2', null],
      );
    });

    test('of the name .jsonl reads every line that is a record where its '
        'first line is none, and gives the others apart with their '
        'lines', () {
      final root = temporaryDirectory();
      final record = jsonEncode(snapshotJson(_ofTheGate));
      writeFile(
        root,
        'all.jsonl',
        'a line\n{"schema": "assay.result/3"}\n$record\n',
      );

      final read = SnapshotFile(p.join(root, 'all.jsonl')).read();

      expect(read.snapshots, hasLength(1));
      expect(
        [for (final refusal in read.refused) refusal.message],
        [contains('Line 1 of the file'), contains('Line 2 of the file')],
      );
    });

    test('says whether it holds no record of a snapshot at all: its record, '
        'or each line of a .jsonl file, is not JSON, no object or of another '
        'schema, and not where one is of a newer version or lacks a field, '
        'and names the file as it was given', () {
      final root = temporaryDirectory();
      final record = jsonEncode(snapshotJson(_ofTheGate));
      bool? holdsNone(String name, String text) {
        writeFile(root, name, text);
        try {
          SnapshotFile(p.join(root, name), shownAs: 'given/$name').read();
        } on SnapshotFileException catch (failure) {
          expect(failure.message, contains('`given/$name`'));
          return failure.holdsNoSnapshot;
        }
        return null;
      }

      expect(holdsNone('text.json', 'a record'), isTrue);
      expect(holdsNone('empty.json', ''), isTrue);
      expect(holdsNone('list.json', '[]'), isTrue);
      expect(holdsNone('result.json', '{"schema": "assay.result/3"}'), isTrue);
      expect(holdsNone('nameless.json', '{"version": 1}'), isTrue);
      expect(holdsNone('first.jsonl', '\n{"schema": "other/1"}\n'), isTrue);
      expect(holdsNone('lines.jsonl', 'a\n{"schema": "other/1"}\n'), isTrue);
      expect(
        holdsNone(
          'newer.json',
          jsonEncode({
            ...snapshotJson(_ofTheGate),
            'schema': 'assay.snapshot/2',
          }),
        ),
        isNull,
      );
      expect(
        holdsNone('lacking.json', '{"schema": "assay.snapshot/1"}'),
        isNull,
      );
      expect(
        holdsNone('later.jsonl', '$record\n{"schema": "other/1"}\n'),
        isNull,
      );
      expect(holdsNone('read.jsonl', '$record\n'), isNull);
    });
  });
}
