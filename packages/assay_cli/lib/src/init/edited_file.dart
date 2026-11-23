import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A text file of a project that a command edits: the root options file or
/// a settings file of an agent, which `init` edits, or a Dart file, which
/// `fix` edits.
///
/// The file is read as UTF-8. A byte order mark at its start is no part of
/// the text that is edited, and is no part of what the edit may change:
/// the file is written with it again where it was read with it.
///
/// A write puts the new text in the place of the old one in one step: the
/// text is whole, in a file of its own, before it takes that place, so a
/// write that is cut short leaves the file as it was and never a part of
/// it. That file is kept under `.dart_tool/assay/` of the project and not
/// beside the file that is written. The directory of a settings file and
/// the project root are watched by other programs and shared with other
/// people: nothing but the file itself appears there, and nothing of a
/// write that failed is left there.
final class EditedFile {
  /// Creates the file at [name], a path relative to [projectRoot] with
  /// forward slashes. Nothing is read or written yet.
  EditedFile(String projectRoot, this.name)
    : _file = File(p.joinAll([projectRoot, ...p.posix.split(name)])),
      _kept = p.joinAll([projectRoot, ...p.posix.split(_keptIn)]);

  /// The directory in which a write keeps its new text until that takes
  /// the place of the file, relative to the project root, with forward
  /// slashes.
  static const _keptIn = '.dart_tool/assay';

  final String _kept;

  /// The path of the file relative to the project root, with forward
  /// slashes.
  final String name;

  final File _file;

  /// Whether the file started with a byte order mark when it was read.
  var _startsWithMark = false;

  /// The three bytes of the byte order mark of UTF-8.
  static const _mark = [0xEF, 0xBB, 0xBF];

  /// The text of the file without its byte order mark, or `null` when
  /// there is no such file.
  ///
  /// Throws a [FileSystemException] when the file cannot be read, and when
  /// what it holds is not valid UTF-8.
  String? read() {
    if (!_file.existsSync()) return null;
    final bytes = _file.readAsBytesSync();
    _startsWithMark =
        bytes.length >= _mark.length &&
        Iterable<int>.generate(
          _mark.length,
        ).every((index) => bytes[index] == _mark[index]);
    try {
      // The decoder leaves a mark at the start out of the text.
      return utf8.decode(bytes);
    } on FormatException {
      throw FileSystemException('it is not valid UTF-8', _file.path);
    }
  }

  /// Writes [text] to the file, behind the byte order mark the file was
  /// read with, where it had one. The directory of the file is created
  /// where there is none.
  ///
  /// The file keeps its mode, and a link stays a link: the file it leads
  /// to is the one that is written. Where the new text cannot be put in
  /// the place of the old one in one step, because it cannot be kept under
  /// `.dart_tool/assay/` or cannot be moved from there, the file is
  /// written where it is.
  ///
  /// Throws a [FileSystemException] when the file cannot be written; what
  /// it held is then as it was, unless the write where it is was cut
  /// short.
  void write(String text) {
    final bytes = [if (_startsWithMark) ..._mark, ...utf8.encode(text)];
    final exists = _file.existsSync();
    if (!exists && FileSystemEntity.isLinkSync(_file.path)) {
      // A link that leads nowhere: its file is created through it, and
      // there is no text to keep whole.
      _file.writeAsBytesSync(bytes);
      return;
    }
    final target = exists ? File(_file.resolveSymbolicLinksSync()) : _file;
    target.parent.createSync(recursive: true);
    // A file that may not be written is not replaced either, though its
    // directory would allow it.
    if (exists) target.openSync(mode: FileMode.append).closeSync();
    try {
      _replace(target, bytes);
    } on FileSystemException {
      target.writeAsBytesSync(bytes);
    }
  }

  /// Puts [bytes] in the place of what [target] holds, or makes [target]
  /// of them where there is no such file. They are whole, in a file of
  /// their own with the mode of [target], before they take that place, and
  /// that file is removed again when they cannot.
  void _replace(File target, List<int> bytes) {
    final written = File(p.join(_kept, '${p.basename(target.path)}.new'));
    try {
      written.parent.createSync(recursive: true);
      written.writeAsBytesSync(bytes, flush: true);
      if (target.existsSync()) _giveModeOf(target, written);
      written.renameSync(target.path);
    } on FileSystemException {
      // The write can have failed before there was such a file.
      if (written.existsSync()) written.deleteSync();
      rethrow;
    }
  }

  /// Gives [written] the mode of [target], where the two differ: a new
  /// file has the mode the operating system gives every new file.
  ///
  /// Throws a [FileSystemException] when the mode cannot be given.
  static void _giveModeOf(File target, File written) {
    final mode = target.statSync().mode & _permissions;
    if (Platform.isWindows || written.statSync().mode & _permissions == mode) {
      return;
    }
    final ProcessResult changed;
    try {
      changed = Process.runSync('chmod', [
        mode.toRadixString(_octal),
        written.path,
      ]);
    } on ProcessException catch (exception) {
      throw FileSystemException(
        'The mode of the file cannot be kept (${exception.message})',
        target.path,
      );
    }
    if (changed.exitCode != 0) {
      throw FileSystemException(
        'The mode of the file cannot be kept',
        target.path,
      );
    }
  }

  /// The bits of a mode that say who may read, write and run a file.
  static const _permissions = 0xFFF;

  /// The base in which the program `chmod` takes a mode.
  static const _octal = 8;
}
