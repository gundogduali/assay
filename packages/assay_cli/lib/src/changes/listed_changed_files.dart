import 'dart:convert';
import 'dart:io';

import 'package:assay_cli/src/changes/change_list.dart';
import 'package:assay_cli/src/changes/changed_files_source.dart';
import 'package:assay_cli/src/mark/project_mark.dart';
import 'package:path/path.dart' as p;

/// The changed files of a project that is in no repository, as a list of
/// changes gives them, with the baseline and the options files before the
/// change as a mark of the project holds them.
///
/// Whether a file the list names is changed or deleted is what is on disk
/// now: a listed file that is no file any more is a deleted file, and a
/// file listed as deleted that is a file again is a changed one, whose
/// before-state is not known. A file the list does not name was not
/// changed, so its before-state is the file as it is.
final class ListedChangedFiles implements ChangedFilesSource {
  /// Creates the source that answers from [list] and [mark], of the
  /// project whose root is the given directory.
  ListedChangedFiles(this._projectRoot, this.list, this.mark);

  final String _projectRoot;

  /// The list of changes the source answers from.
  final ChangeList list;

  /// The mark of the project at the start of the change.
  final ProjectMark mark;

  late final List<String> _listed = [...list.changed.keys, ...list.deleted]
    ..sort();

  @override
  List<String> changedFiles() => [
    for (final path in _listed)
      if (_isFile(path)) path,
  ];

  @override
  List<String> deletedFiles() => [
    for (final path in _listed)
      if (!_isFile(path)) path,
  ];

  /// None: the list names the changed files wherever they are, also
  /// inside a repository of their own.
  @override
  List<String> separateRepositoriesWithChanges() => const [];

  @override
  BeforeState beforeStateOf(String file) {
    final path = pathInsideProject(file);
    if (list.changed[path] case final before?) return before;
    return list.deleted.contains(path)
        ? const UnknownBeforeState()
        : _asItIs(path);
  }

  @override
  Map<String, BeforeState> beforeStatesOf(List<String> files) => {
    for (final file in files) file: beforeStateOf(file),
  };

  /// The baseline as the mark holds it.
  @override
  BeforeState baselineBefore() => mark.baseline.before;

  /// The options file as the mark holds it: the mark was taken of every
  /// file the configuration was read from, inside the project or outside.
  @override
  BeforeState optionsFileBefore(Uri address, {required String? file}) =>
      mark.configuration.before(address);

  /// The file at [path] as it is now, as a before-state.
  BeforeState _asItIs(String path) {
    try {
      return BeforeText(
        utf8.decode(
          File(_absolute(path)).readAsBytesSync(),
          allowMalformed: true,
        ),
      );
    } on FileSystemException {
      return const NoBeforeState();
    }
  }

  bool _isFile(String path) => FileSystemEntity.isFileSync(_absolute(path));

  String _absolute(String path) =>
      p.joinAll([_projectRoot, ...p.posix.split(path)]);
}
