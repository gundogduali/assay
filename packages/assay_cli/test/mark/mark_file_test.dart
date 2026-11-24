import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/assay_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../support/baselines.dart';
import '../support/configuration_marks.dart';
import '../support/json_values.dart';
import '../support/throwaway_repository.dart';

final _at = DateTime.utc(2026, 11, 24, 9, 30);

/// A baseline of one entry under one growth record.
final _baseline = Baseline(
  growth: [
    BaselineGrowthRecord(seq: 1, at: DateTime.utc(2026, 11, 20, 12), added: 1),
  ],
  entries: [entryOf(file: 'lib/a.dart').stampedWith(1)],
);

const _options = 'analyzer:\n  exclude: [build/**]\n';

/// Takes the mark of the project at [root] now, with [crossFile] as its
/// cross-file mark where given.
ProjectMark _taken(String root, {CrossFileMark? crossFile}) =>
    ProjectMark.taken(
      root,
      MarkMeans(
        configurationMark: markOf(root),
        crossFileMark: crossFile,
        git: hermeticGit,
      ),
    );

/// Writes [mark] to a file below [root] and reads it back.
({ProjectMark mark, DateTime takenAt}) _roundTrip(
  String root,
  ProjectMark mark,
) {
  final file = MarkFile(p.join(root, '.dart_tool', 'assay', 'mark.json'))
    ..write(mark, takenAt: _at);
  return file.read();
}

/// The address of the root options file of the project at [root].
Uri _optionsFileOf(String root) {
  final project = Project(root);
  addTearDown(project.dispose);
  return project.optionsFileAddress;
}

/// The JSON object the mark file at [path] holds.
Map<String, Object?> _jsonAt(String path) =>
    jsonObject(jsonDecode(File(path).readAsStringSync()));

void main() {
  group('a mark of a project in a repository', () {
    test('holds the commit that is checked out, and reads back as it was '
        'written: every part of it', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int a = 1;\n')
        ..write('analysis_options.yaml', _options)
        ..write(Baseline.fileName, _baseline.toText());
      final checkedOut = repository.commit();
      final standing = CrossFileMark(['a' * 64, 'b' * 64]);
      final mark = _taken(repository.root, crossFile: standing);

      final read = _roundTrip(repository.root, mark);

      expect(read.takenAt, _at);
      expect(read.mark.base, SessionBase.commit(checkedOut));
      expect(read.mark.ignored, IgnoredFiles(const []));
      expect(read.mark.baseline.before, BeforeText(_baseline.toText()));
      final options = _optionsFileOf(repository.root);
      expect(
        read.mark.configuration.before(options),
        const BeforeText(_options),
      );
      expect(read.mark.crossFile, standing);
    });

    test('says that there was no commit, in a repository with none', () {
      final repository = ThrowawayRepository.create()
        ..write('lib/a.dart', 'int a = 1;\n');

      final read = _roundTrip(repository.root, _taken(repository.root));

      expect(read.mark.base, const SessionBase.noCommit());
    });

    test('holds the Dart files git ignores', () {
      final repository = ThrowawayRepository.create()
        ..write('.gitignore', 'lib/generated.dart\n')
        ..write('lib/a.dart', 'int a = 1;\n')
        ..write('lib/generated.dart', 'int generated = 1;\n')
        ..commit();

      final read = _roundTrip(repository.root, _taken(repository.root));

      expect(read.mark.ignored, IgnoredFiles(const ['lib/generated.dart']));
    });
  });

  group('a mark of a project in no repository', () {
    test('holds no commit and no ignored files, says so in the file, and '
        'holds the baseline and the options files all the same', () {
      final root = temporaryDirectory();
      writeFile(root, 'lib/a.dart', 'int a = 1;\n');
      writeFile(root, Baseline.fileName, _baseline.toText());
      final mark = _taken(root);

      final read = _roundTrip(root, mark);

      expect(read.mark.base, isNull);
      expect(read.mark.ignored, isNull);
      expect(read.mark.baseline.before, BeforeText(_baseline.toText()));
      final json = _jsonAt(p.join(root, '.dart_tool', 'assay', 'mark.json'));
      expect(json['repository'], isFalse);
    });

    test('says that there was no baseline and no options file, where there '
        'was none', () {
      final root = temporaryDirectory();

      final read = _roundTrip(root, _taken(root));

      expect(read.mark.baseline.before, const NoBeforeState());
      final options = _optionsFileOf(root);
      expect(read.mark.configuration.before(options), const NoBeforeState());
    });

    test('holds no cross-file mark where none was taken, which is not an '
        'empty one', () {
      final root = temporaryDirectory();

      expect(_roundTrip(root, _taken(root)).mark.crossFile, isNull);
      expect(
        _roundTrip(
          root,
          _taken(root, crossFile: CrossFileMark.empty),
        ).mark.crossFile,
        CrossFileMark.empty,
      );
    });
  });

  group('the mark file', () {
    test('names its format, its version and the version of assay, and '
        'leaves no other file behind', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'marks', 'mark.json');

      MarkFile(path).write(_taken(root), takenAt: _at);

      final json = _jsonAt(path);
      expect(json['format'], 'assay-mark');
      expect(json['schema'], MarkFile.schema);
      expect(json['assay'], assayVersion);
      expect(json['takenAt'], '2026-11-24T09:30:00.000Z');
      expect(Directory(p.dirname(path)).listSync().map((file) => file.path), [
        path,
      ]);
    });

    test('takes the place of a mark taken earlier', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'mark.json');
      MarkFile(path).write(_taken(root), takenAt: _at);
      writeFile(root, Baseline.fileName, _baseline.toText());

      MarkFile(path).write(_taken(root), takenAt: _at);

      expect(
        MarkFile(path).read().mark.baseline.before,
        BeforeText(_baseline.toText()),
      );
    });

    test('cannot be written where a directory stands, and nothing is left '
        'behind', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'mark.json');
      Directory(path).createSync();

      expect(
        () => MarkFile(path).write(_taken(root), takenAt: _at),
        throwsA(isA<FileSystemException>()),
      );
      expect(Directory(root).listSync().map((file) => file.path), [path]);
    });

    test('is not read where it is missing, is no JSON, is of another '
        'version or holds a part that is not one', () {
      final root = temporaryDirectory();
      final path = p.join(root, 'mark.json');
      Matcher fails(String text) => throwsA(
        isA<MarkFileException>().having(
          (failure) => failure.message,
          'message',
          contains(text),
        ),
      );

      expect(() => MarkFile(path).read(), fails('could not read the mark'));
      writeFile(root, 'mark.json', 'a mark');
      expect(() => MarkFile(path).read(), fails('it is not JSON'));
      MarkFile(path).write(_taken(root), takenAt: _at);
      final json = _jsonAt(path);
      writeFile(root, 'mark.json', jsonEncode({...json, 'schema': 99}));
      expect(() => MarkFile(path).read(), fails('version 99'));
      writeFile(
        root,
        'mark.json',
        jsonEncode({
          ...json,
          'parts': {...jsonObject(json['parts']), 'crossFileMark': 'none'},
        }),
      );
      expect(() => MarkFile(path).read(), fails('`crossFileMark`'));
      writeFile(
        root,
        'mark.json',
        jsonEncode({...json, 'parts': <String, Object?>{}}),
      );
      expect(() => MarkFile(path).read(), fails('no mark of a project'));
    });
  });
}
