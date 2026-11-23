import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A text file of a project that `init` edits: the root options file, or a
/// settings file of an agent.
///
/// The file is read as UTF-8. A byte order mark at its start is no part of
/// the text that is edited, and is no part of what the edit may change:
/// the file is written with it again where it was read with it.
final class EditedFile {
  /// Creates the file at [name], a path relative to [projectRoot] with
  /// forward slashes. Nothing is read or written yet.
  EditedFile(String projectRoot, this.name)
    : _file = File(p.joinAll([projectRoot, ...p.posix.split(name)]));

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
  /// Throws a [FileSystemException] when the file cannot be written.
  void write(String text) {
    _file.parent.createSync(recursive: true);
    _file.writeAsBytesSync([
      if (_startsWithMark) ..._mark,
      ...utf8.encode(text),
    ]);
  }
}
