import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/failure_text.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// A list of the changes of a project that is in no repository: which
/// files a change changed and deleted, and what each changed file was
/// before. Whatever keeps a record of what it changed, such as the plugin
/// of an agent, writes it where git cannot say what changed, and hands it
/// to `gate --changes`.
///
/// It is one JSON object, of which both keys may be left out:
///
/// ```json
/// {
///   "changed": [
///     {"path": "lib/a.dart", "before": {"text": "int a() => 1;\n"}},
///     {"path": "lib/b.dart", "before": {"file": "/tmp/before/b.dart"}},
///     {"path": "lib/c.dart", "before": {"absent": true}},
///     {"path": "lib/d.dart", "before": {"unknown": true}}
///   ],
///   "deleted": ["lib/e.dart"]
/// }
/// ```
///
/// Each path is relative to the project root, with forward slashes, and is
/// named once in the whole list. The before-state of a changed file is its
/// text, the text of another file, so that a large text need not be held
/// in the list, by a path absolute or relative to the project root, that
/// it did not exist, or that it is not known.
@immutable
final class ChangeList {
  /// Creates the list of [changed] files, each with its before-state, and
  /// of [deleted] ones.
  ChangeList({
    required Map<String, BeforeState> changed,
    required Iterable<String> deleted,
  }) : changed = Map.unmodifiable(changed),
       deleted = List.unmodifiable(deleted);

  /// The list in the file at [path], an absolute path, given as [named],
  /// of the project whose root is [projectRoot].
  ///
  /// Throws a [ChangeListException] when the file cannot be read, when it
  /// is not a list of changes as the class describes it, when it names a
  /// path that is not inside the project, and when a file it gives as a
  /// before-state cannot be read.
  factory ChangeList.read(
    String path, {
    required String named,
    required String projectRoot,
  }) {
    final String text;
    try {
      text = File(path).readAsStringSync();
    } on FileSystemException catch (exception) {
      throw ChangeListException(
        'assay could not read the list of changes at `$named`: '
        '${fileErrorText(exception)}.',
      );
    }
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw _Reader(named, projectRoot).malformed('it is not JSON');
    }
    return _Reader(named, projectRoot).listOf(json);
  }

  /// The changed files by their paths, each with what it was before.
  final Map<String, BeforeState> changed;

  /// The deleted files by their paths.
  final List<String> deleted;
}

/// A list of changes cannot be read.
@immutable
final class ChangeListException implements Exception {
  /// Creates the exception that [message] describes.
  const ChangeListException(this.message);

  /// Why, in sentences.
  final String message;

  @override
  String toString() => message;
}

/// Reads the list of changes given as [_named] of the project whose root
/// is [_projectRoot].
final class _Reader {
  _Reader(this._named, this._projectRoot);

  final String _named;

  final String _projectRoot;

  final _seen = <String>{};

  ChangeList listOf(Object? json) {
    if (json is! Map<String, Object?>) throw malformed('it is no JSON object');
    for (final key in json.keys) {
      if (key != 'changed' && key != 'deleted') {
        throw malformed(
          'it has the key `$key`, which a list of changes has not',
        );
      }
    }
    final changed = <String, BeforeState>{
      for (final entry in _listAt(json, 'changed')) ..._changedEntry(entry),
    };
    final deleted = [
      for (final entry in _listAt(json, 'deleted'))
        switch (entry) {
          final String path => _pathOf(path),
          _ => throw malformed('an entry of `deleted` is no path'),
        },
    ];
    return ChangeList(changed: changed, deleted: deleted);
  }

  /// The list under [key] of [json], empty where there is none.
  List<Object?> _listAt(Map<String, Object?> json, String key) =>
      switch (json[key]) {
        null => const [],
        final List<Object?> list => list,
        _ => throw malformed('its `$key` is no JSON array'),
      };

  /// The changed file [entry] names, with its before-state.
  Map<String, BeforeState> _changedEntry(Object? entry) {
    if (entry case {
      'path': final String named,
      'before': final Object? before,
    } when entry.length == 2) {
      final path = _pathOf(named);
      return {path: _beforeOf(before, path)};
    }
    throw malformed(
      'an entry of `changed` is no object of a `path` and a `before`',
    );
  }

  /// The before-state that [before] gives of the file at [path].
  BeforeState _beforeOf(Object? before, String path) => switch (before) {
    {'text': final String text} when before.length == 1 => BeforeText(text),
    {'file': final String file} when before.length == 1 => _textOf(file, path),
    {'absent': true} when before.length == 1 => const NoBeforeState(),
    {'unknown': true} when before.length == 1 => const UnknownBeforeState(),
    _ => throw malformed(
      'the `before` of `$path` is none of {"text": …}, {"file": …}, '
      '{"absent": true} and {"unknown": true}',
    ),
  };

  /// The text of the file at [file], which the list gives as what the file
  /// at [path] was before.
  BeforeText _textOf(String file, String path) {
    try {
      final bytes = File(p.join(_projectRoot, file)).readAsBytesSync();
      return BeforeText(utf8.decode(bytes, allowMalformed: true));
    } on FileSystemException catch (exception) {
      throw ChangeListException(
        'assay could not read `$file`, which the list of changes at '
        '`$_named` gives as what `$path` was before: '
        '${fileErrorText(exception)}.',
      );
    }
  }

  /// [named] as a path inside the project, which the list has named for
  /// the first time.
  String _pathOf(String named) {
    final path = _insideProject(named);
    if (path == null) {
      throw malformed(
        'it names `$named`, which is not a path inside the project, '
        'relative to its root with forward slashes',
      );
    }
    if (!_seen.add(path)) throw malformed('it names `$path` twice');
    return path;
  }

  /// [named] as a source of changed files names a file, or `null` where it
  /// is not a path inside the project with forward slashes.
  static String? _insideProject(String named) =>
      named.contains(r'\') ? null : pathInsideProjectOrNull(named);

  ChangeListException malformed(String why) => ChangeListException(
    'The list of changes at `$_named` cannot be used: $why. It is a JSON '
    'object such as {"changed": [{"path": "lib/a.dart", "before": '
    '{"text": "…"}}], "deleted": ["lib/b.dart"]}, with each path relative '
    'to the project root.',
  );
}
