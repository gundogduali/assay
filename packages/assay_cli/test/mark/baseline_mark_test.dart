import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baselines.dart';
import '../support/configuration_marks.dart';
import '../support/json_values.dart';
import '../support/throwaway_repository.dart';

final _first = DateTime.utc(2026, 11, 22, 10);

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

/// Takes the mark of the project at [root] now, and returns its baseline
/// mark and its change base.
({BaselineMark baseline, ChangeBase? base}) _taken(
  String root, {
  void Function(BaselineException)? onUnreadableBaseline,
}) {
  final mark = ProjectMark.taken(
    root,
    MarkMeans(
      configurationMark: markOf(root),
      git: hermeticGit,
      onUnreadableBaseline: onUnreadableBaseline,
    ),
  );
  return (baseline: mark.baseline, base: mark.base);
}

/// A mark file below [root] that holds a mark of the project whose part
/// [entry] is [value].
MarkFile _markFileWith(String root, String entry, Object value) {
  final file = MarkFile(p.join(root, 'mark.json'))
    ..write(
      ProjectMark.taken(
        root,
        MarkMeans(configurationMark: markOf(root), git: hermeticGit),
      ),
      takenAt: _first,
    );
  final json = jsonObject(jsonDecode(File(file.path).readAsStringSync()));
  final parts = {...jsonObject(json['parts']), entry: value};
  File(file.path).writeAsStringSync(jsonEncode({...json, 'parts': parts}));
  return file;
}

void main() {
  group('the baseline mark of a mark of the project', () {
    test('is the baseline as it was when the mark was taken: its '
        'fingerprints and its last growth record are read from it', () {
      final root = temporaryDirectory();
      writeFile(root, Baseline.fileName, _baseline.toText());

      final mark = _taken(root).baseline;

      expect(mark.before, BeforeText(_baseline.toText()));
      final marked = Baseline.parse(switch (mark.before) {
        BeforeText(:final text) => text,
        final other => fail('Not the text of a baseline: $other'),
      });
      expect(marked.fingerprints, _baseline.fingerprints);
      expect(marked.lastGrowthRecord?.seq, 1);
      expect(marked.lastGrowthRecord?.added, 2);
    });

    test('says that there was no baseline, in a project without a baseline '
        'file', () {
      final root = temporaryDirectory();

      expect(_taken(root).baseline.before, const NoBeforeState());
    });

    test('says that the baseline is not known when the baseline file '
        'cannot be read; the mark is taken all the same, and the caller is '
        'told why', () {
      final root = temporaryDirectory();
      writeFile(root, Baseline.fileName, 'not a baseline');
      final told = <String>[];

      final mark = _taken(
        root,
        onUnreadableBaseline: (failure) => told.add(failure.message),
      ).baseline;

      expect(mark.before, const UnknownBeforeState());
      expect(told, [startsWith('The baseline file cannot be read: ')]);
    });

    test('is taken in a repository as well, beside the change base', () {
      final repository = ThrowawayRepository.create()
        ..write(Baseline.fileName, _baseline.toText());
      final checkedOut = repository.commit();

      final (:baseline, :base) = _taken(repository.root);

      expect(baseline.before, BeforeText(_baseline.toText()));
      expect(base, ChangeBase.commit(checkedOut));
    });

    test('cannot be read from an entry that is no baseline mark', () {
      for (final value in [
        'a baseline',
        {'baseline': 'held'},
      ]) {
        final root = temporaryDirectory();
        final file = _markFileWith(root, BaselineMark.entry, value);

        expect(
          file.read,
          throwsA(
            isA<MarkFileException>().having(
              (exception) => exception.message,
              'message',
              contains('is not a baseline mark'),
            ),
          ),
          reason: 'the entry $value',
        );
      }
    });
  });
}
