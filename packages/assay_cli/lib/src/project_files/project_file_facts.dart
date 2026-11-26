import 'dart:convert';
import 'dart:typed_data';

import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay_cli/src/project/project.dart';

/// What the project-file checks of one run read: the files of the project
/// that a check asks for, each read once for every check, and the files
/// that a check could not judge, with why.
///
/// A file is named by its path relative to the project root, with forward
/// slashes, the form a result names it in. Nothing is read before a check
/// asks for it.
final class ProjectFileFacts {
  /// Creates the facts of [project], whose files are read through
  /// [provider], the file system on disk unless given.
  ProjectFileFacts(this.project, {ResourceProvider? provider})
    : _provider = provider ?? PhysicalResourceProvider.INSTANCE;

  /// The project whose files are read.
  final Project project;

  final ResourceProvider _provider;

  /// The bytes of each file asked for, by its path; `null` for one that is
  /// not there or cannot be read.
  final Map<String, Uint8List?> _bytes = {};

  /// The text of each file asked for as text, by its path; `null` for one
  /// that is not there, cannot be read or is no UTF-8 text.
  final Map<String, String?> _texts = {};

  /// Why each file that a check could not judge was not judged, by its
  /// path.
  final Map<String, String> _whyNotChecked = {};

  /// The bytes of the file at [path], read when first asked for, or `null`
  /// when there is no file at [path] or it cannot be read.
  Uint8List? bytesOf(String path) =>
      _bytes.putIfAbsent(path, () => _read(path));

  /// The text of the file at [path], read as UTF-8 when first asked for, or
  /// `null` when there is no file at [path], it cannot be read, or what it
  /// holds is no UTF-8 text.
  String? textOf(String path) => _texts.putIfAbsent(path, () {
    final bytes = bytesOf(path);
    if (bytes == null) return null;
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return null;
    }
  });

  /// The paths of the files that were read, in their order: those asked
  /// for that are there and could be read.
  List<String> get filesRead => [
    for (final MapEntry(key: path, value: bytes) in _bytes.entries)
      if (bytes != null) path,
  ]..sort();

  /// Says that the checks could not judge the file at [path], for the
  /// reason [why] gives in a sentence of its own, such as that it is not of
  /// the format it should be. The first reason given for a file is kept,
  /// so that a file that several checks read is named once.
  void notChecked(String path, {required String why}) =>
      _whyNotChecked.putIfAbsent(path, () => why);

  /// Why each file that the checks could not judge was not judged, by its
  /// path, in the order of the paths.
  Map<String, String> get whyNotChecked => {
    for (final path in _whyNotChecked.keys.toList()..sort())
      path: _whyNotChecked[path] ?? '',
  };

  Uint8List? _read(String path) {
    final file = _provider.getFile(project.absolutePath(path));
    try {
      return file.exists ? file.readAsBytesSync() : null;
    } on FileSystemException {
      // A file that cannot be read is no file a check can judge.
      return null;
    }
  }
}
