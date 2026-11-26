import 'dart:convert';
import 'dart:io' as io;
import 'dart:math';
import 'dart:typed_data';

import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay/assay.dart';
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
  /// [provider], the file system on disk unless given; on a change, which
  /// [touched] says the files of, by whether it touched each.
  ProjectFileFacts(
    this.project, {
    ResourceProvider? provider,
    bool Function(String path)? touched,
  }) : _provider = provider ?? PhysicalResourceProvider.INSTANCE,
       _touched = touched;

  /// The project whose files are read.
  final Project project;

  final ResourceProvider _provider;

  /// Whether the change under judgement touched the file at a path, or
  /// `null` where the run is on the project as it is.
  final bool Function(String path)? _touched;

  /// The files a check set aside, see [judgesAlone].
  final Set<String> _setAside = {};

  /// The names of the checks that judged no file, see [judgedNoFile].
  final Set<String> _judgingNoFile = {};

  /// Whether a check that judges each of its files apart from the others,
  /// as the check of the shipped files does, judges the file at [path] in
  /// this run: every file in a run on the project as it is, and on a
  /// change only a file the change touched, wrote or created, unless it
  /// touched the file [listedBy] that says which files the check judges,
  /// as the pubspec declares the assets: every file is judged then. A
  /// result in any other file stood before the change, which touched
  /// neither, so reading the file would find nothing the change made. A
  /// file not judged so is set aside: the run says so, and the baseline
  /// keeps the entries of its results.
  bool judgesAlone(String path, {String? listedBy}) {
    if (_touched case final touched?
        when !touched(path) && (listedBy == null || !touched(listedBy))) {
      _setAside.add(path);
      return false;
    }
    return true;
  }

  /// The files that a check set aside, as [judgesAlone] says, in the order
  /// of their paths: none in a run on the project as it is.
  List<String> get setAside => _setAside.toList()..sort();

  /// Says that [check] could not tell which files it judges, so that it
  /// judged none, because of the file at [path], which it could not judge
  /// for the reason [why] gives (see [notChecked]): as the check of the
  /// shipped files cannot where the pubspec says nothing of what ships.
  /// The baseline keeps every entry of the check then, in whatever file.
  void judgedNoFile(
    ProjectFileCheck check, {
    required String path,
    required String why,
  }) {
    _judgingNoFile.add(check.key);
    notChecked(path, why: why);
  }

  /// The names of the checks that judged no file, as [judgedNoFile] says.
  Set<String> get checksThatJudgedNoFile => {..._judgingNoFile};

  /// The bytes of each file asked for, by its path; `null` for one that is
  /// not there or cannot be read.
  final Map<String, Uint8List?> _bytes = {};

  /// The text of each file asked for as text, by its path; `null` for one
  /// that is not there, cannot be read or is no UTF-8 text.
  final Map<String, String?> _texts = {};

  /// Why each file that a check could not judge was not judged, by its
  /// path.
  final Map<String, String> _whyNotChecked = {};

  /// The paths of the files of which only the start was read.
  final Set<String> _started = {};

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

  /// The first [length] bytes of the file at [path], or all of them for a
  /// shorter file, read without the rest of a longer file; `null` when
  /// there is no file at [path] or it cannot be read. A file read whole
  /// before is not read again.
  Uint8List? startOf(String path, int length) {
    if (_bytes.containsKey(path)) {
      final bytes = bytesOf(path);
      return bytes?.sublist(0, min(length, bytes.length));
    }
    final start = _readStart(path, length);
    if (start != null) _started.add(path);
    return start;
  }

  /// The paths of the files that were read, in their order: those asked
  /// for that are there and could be read, whole or their start.
  List<String> get filesRead => {
    for (final MapEntry(key: path, value: bytes) in _bytes.entries)
      if (bytes != null) path,
    ..._started,
  }.toList()..sort();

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

  /// The first [length] bytes of the file at [path]. A file system that is
  /// not the one on disk is read through the whole file.
  Uint8List? _readStart(String path, int length) {
    if (_provider is! PhysicalResourceProvider) {
      final bytes = _read(path);
      return bytes?.sublist(0, min(length, bytes.length));
    }
    if (_isIrregular(path)) return null;
    try {
      final file = io.File(project.absolutePath(path)).openSync();
      try {
        return file.readSync(length);
      } finally {
        file.closeSync();
      }
    } on io.FileSystemException {
      // A file that cannot be read is no file a check can judge.
      return null;
    }
  }

  /// Whether the file at [path] on disk is there and is no regular file,
  /// as a named pipe or a device is, through any link: reading one could
  /// wait for a writer for ever or never come to an end, so it is never
  /// opened, and the facts say that no check judged it.
  bool _isIrregular(String path) {
    if (isRegularFile(project.absolutePath(path)) ||
        !io.File(project.absolutePath(path)).existsSync()) {
      return false;
    }
    notChecked(
      path,
      why:
          '`$path` is no regular file, such as a named pipe or a device, so '
          'no check judged it.',
    );
    return true;
  }

  Uint8List? _read(String path) {
    if (_provider is PhysicalResourceProvider && _isIrregular(path)) {
      return null;
    }
    final file = _provider.getFile(project.absolutePath(path));
    try {
      return file.exists ? file.readAsBytesSync() : null;
    } on FileSystemException {
      // A file that cannot be read is no file a check can judge.
      return null;
    }
  }
}

/// Whether the file at the absolute [path] is a regular file, through any
/// link: no directory, named pipe, socket or device.
bool isRegularFile(String path) =>
    io.FileSystemEntity.typeSync(path) == io.FileSystemEntityType.file;
