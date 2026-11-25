/// A change of a project since a mark, as whatever keeps a record of what
/// it changes hands it to the gate: a mark of the project that `assay
/// mark` took when the change started, and, where the mark was taken in no
/// repository, a list of the files touched since, each with what it held
/// then.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'gate_runs.dart';

/// The mark file of a listed change, relative to the project root.
const listedChangeMark = '.dart_tool/assay/test-mark.json';

/// The list of the changes of a listed change, relative to the project
/// root.
const listedChangeList = '.dart_tool/assay/test-changes.json';

/// A change of a project that started when the mark was taken.
final class ListedChange {
  ListedChange._(this.root, this._before);

  /// Starts a change of the project at [root]: takes its mark with `assay
  /// mark`, with the results of the cross-file checks that stand where
  /// [crossFile] says so and else without, under [setup], and keeps what
  /// each of its files holds now.
  static Future<ListedChange> start(
    String root, {
    RunSetup setup = const RunSetup(),
    bool crossFile = false,
  }) async {
    final run = await runProgram(root, [
      'mark',
      '--out',
      listedChangeMark,
      if (crossFile) '--cross-file',
    ], setup: setup);
    expect(run.exitCode, 0, reason: run.err);
    return ListedChange._(root, _textsBelow(root));
  }

  /// The root directory of the project.
  final String root;

  /// What each file of the project held when the change started, by its
  /// path relative to the root with forward slashes.
  final Map<String, String> _before;

  final _touched = <String>{};

  final _unknown = <String>{};

  /// Records that the change touched the file at [path], a path relative
  /// to the project root with forward slashes: wrote it, created it or
  /// deleted it. The list gives what the file held when the change started
  /// as its before-state, unless [beforeUnknown] says that it is not known.
  void touch(String path, {bool beforeUnknown = false}) {
    _touched.add(path);
    if (beforeUnknown) _unknown.add(path);
  }

  /// The options of `gate` that judge this change: the mark, and where it
  /// was taken in no repository the list, which is written now, with every
  /// file touched so far. A touched file that is gone is a deleted one, or
  /// none where it did not exist when the change started.
  List<String> get options {
    if (_markedInARepository) return ['--since', listedChangeMark];
    final changed = <Map<String, Object?>>[];
    final deleted = <String>[];
    for (final path in _touched) {
      final exists = File(_pathOf(path)).existsSync();
      final before = _before[path];
      if (!exists) {
        if (before != null) deleted.add(path);
        continue;
      }
      changed.add({
        'path': path,
        'before': _unknown.contains(path)
            ? {'unknown': true}
            : before == null
            ? {'absent': true}
            : {'text': before},
      });
    }
    File(_pathOf(listedChangeList))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({'changed': changed, 'deleted': deleted}));
    return ['--since', listedChangeMark, '--changes', listedChangeList];
  }

  /// Whether the mark was taken in a repository: git then says what
  /// changed, and the gate takes no list.
  bool get _markedInARepository {
    final mark = jsonDecode(File(_pathOf(listedChangeMark)).readAsStringSync());
    return switch (mark) {
      {'parts': {'base': _?}} => true,
      _ => false,
    };
  }

  String _pathOf(String path) => p.joinAll([root, ...p.posix.split(path)]);

  /// What each file below [root] holds that is text, but those under
  /// `.dart_tool/`, by its path relative to [root] with forward slashes.
  static Map<String, String> _textsBelow(String root) => {
    for (final entity in Directory(root).listSync(recursive: true))
      if (entity is File)
        if (p.posix.joinAll(p.split(p.relative(entity.path, from: root)))
            case final path when !path.startsWith('.dart_tool/'))
          path: ?_textOf(entity),
  };

  static String? _textOf(File file) {
    try {
      return file.readAsStringSync();
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }
}

/// The change of each project of the tests that started one, by its root.
final _started = <String, ListedChange>{};

/// Starts the change of the project at [root], as [ListedChange.start]
/// does, and keeps it for [touched] and [changeOptions].
Future<ListedChange> startChange(
  String root, {
  RunSetup setup = const RunSetup(),
  bool crossFile = false,
}) async => _started[root] = await ListedChange.start(
  root,
  setup: setup,
  crossFile: crossFile,
);

/// Records that the change of the project at [root] touched the file at
/// [path], a path relative to the root with forward slashes.
void touched(String root, String path, {bool beforeUnknown = false}) =>
    (_started[root] ?? fail('No change was started in `$root`.')).touch(
      path,
      beforeUnknown: beforeUnknown,
    );

/// The options of `gate` that judge the change of the project at [root].
List<String> changeOptions(String root) =>
    (_started[root] ?? fail('No change was started in `$root`.')).options;
