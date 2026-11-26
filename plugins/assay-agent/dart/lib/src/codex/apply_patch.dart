import 'package:assay_agent/src/ledger/file_touch.dart';

/// A patch of Codex's edit tool `apply_patch`, read from its text: the
/// hunks it is made of, each the addition, the removal or the update of one
/// file, in the order the patch names them. It does not change.
///
/// A patch is written as
///
///     *** Begin Patch
///     *** Environment ID: <environment>     (optional, once)
///     *** Add File: <path>
///     +<a line of the new file>
///     *** Delete File: <path>
///     *** Update File: <path>
///     *** Move to: <path>                   (optional)
///     @@ <a line of the file>               (optional for the first chunk)
///      <a line that stays>
///     -<a line that goes>
///     +<a line that comes>
///     *** End of File                       (optional)
///     *** End Patch
///
/// where an update is made of chunks, each begun by a `@@` line, which may
/// name a line of the file the chunk comes after, but for a first chunk
/// that needs none. The text is read as Codex reads it, with the same
/// leniency: white space around the text and around the markers of the
/// hunks, a carriage return at the end of a line, an empty line in a chunk
/// as an empty line that stays, and a patch wrapped in a here-document,
/// from a line `<<EOF`, `<<'EOF'` or `<<"EOF"` to a line that ends with
/// `EOF`, which Codex unwraps.
final class Patch {
  Patch._(this.environment, List<PatchHunk> hunks)
    : hunks = List.unmodifiable(hunks);

  /// Reads [text], the text of a patch.
  ///
  /// Throws a [FormatException] when [text] is not a patch: Codex then
  /// applies none of it.
  factory Patch.read(String text) {
    final lines = _patchLines(text);
    final reader = _PatchReader();
    // The first line begins the patch and the last ends it.
    for (var index = 1; index < lines.length - 1; index++) {
      reader.take(lines[index], number: index + 1);
    }
    return reader.done();
  }

  /// The environment the patch names its files in, where it names one:
  /// with several environments in a session, a patch can be applied in
  /// another than the one the session works in. `null` where it names
  /// none, and its files are those of the directory the session works in.
  final String? environment;

  /// The hunks of the patch, in the order it names them.
  final List<PatchHunk> hunks;
}

/// One hunk of a [Patch]: what it does to one file, which it names by
/// [path] as it stands in the patch, absolute or relative to the
/// directory the patch is applied in.
sealed class PatchHunk {
  const PatchHunk(this.path);

  /// The file, as the patch names it.
  final String path;
}

/// A hunk that adds a file, whose lines it writes whole. Codex writes them
/// over a file of the same path where there is one, and the patch does not
/// say whether there was.
final class AddFileHunk extends PatchHunk {
  /// Creates the addition of the file at [path].
  const AddFileHunk(super.path);

  @override
  String toString() => 'AddFileHunk($path)';
}

/// A hunk that removes a file.
final class DeleteFileHunk extends PatchHunk {
  /// Creates the removal of the file at [path].
  const DeleteFileHunk(super.path);

  @override
  String toString() => 'DeleteFileHunk($path)';
}

/// A hunk that updates a file: it replaces texts in it, chunk by chunk,
/// and moves it to another path where [movedTo] names one.
final class UpdateFileHunk extends PatchHunk {
  /// Creates the update of the file at [path] by [chunks], moved to
  /// [movedTo] where it is given.
  UpdateFileHunk(super.path, {required List<TextReplaced> chunks, this.movedTo})
    : chunks = List.unmodifiable(chunks);

  /// The path the file is moved to, or `null` where it stays.
  final String? movedTo;

  /// The chunks of the update, in the order of their places in the file,
  /// each as the text that stood there and the text that stands there
  /// now: the earlier text is the chunk's lines that stay and that go, the
  /// later text its lines that stay and that come, each line ending with a
  /// line feed.
  final List<TextReplaced> chunks;

  @override
  String toString() =>
      'UpdateFileHunk($path, ${chunks.length} chunks'
      '${movedTo == null ? '' : ', to $movedTo'})';
}

const _beginPatch = '*** Begin Patch';
const _endPatch = '*** End Patch';
const _environmentId = '*** Environment ID:';
const _addFile = '*** Add File: ';
const _deleteFile = '*** Delete File: ';
const _updateFile = '*** Update File: ';
const _moveTo = '*** Move to: ';
const _endOfFile = '*** End of File';
const _chunk = '@@';
const _chunkAfter = '@@ ';

/// The first lines of a here-document that wraps a patch.
const _hereDocuments = {'<<EOF', "<<'EOF'", '<<"EOF"'};

/// The fewest lines of a patch in a here-document: the two of the
/// here-document, and the two that begin and end the patch.
const _fewestWrappedLines = 4;

/// The lines of the patch [text], from the line that begins it to the line
/// that ends it, unwrapped from a here-document.
List<String> _patchLines(String text) {
  final lines = [
    for (final line in text.trim().split('\n')) _withoutReturn(line),
  ];
  final problem = _boundsOf(lines);
  if (problem == null) return lines;
  if (lines.length < _fewestWrappedLines ||
      !_hereDocuments.contains(lines.first) ||
      !lines.last.endsWith('EOF')) {
    throw FormatException(problem);
  }
  final unwrapped = lines.sublist(1, lines.length - 1);
  if (_boundsOf(unwrapped) case final inner?) throw FormatException(inner);
  return unwrapped;
}

String _withoutReturn(String line) =>
    line.endsWith('\r') ? line.substring(0, line.length - 1) : line;

/// What is wrong with the first or the last of [lines], the lines of a
/// patch; `null` where they begin and end it.
String? _boundsOf(List<String> lines) {
  if (lines.first.trim() != _beginPatch) {
    return 'The patch does not begin with `$_beginPatch`';
  }
  if (lines.last.trim() != _endPatch) {
    return 'The patch does not end with `$_endPatch`';
  }
  return null;
}

/// The reading of the lines of a patch between the line that begins it
/// and the line that ends it, one at a time.
final class _PatchReader {
  final _hunks = <PatchHunk>[];

  String? _environment;

  /// The update that is read, until the next hunk or the end.
  _Update? _update;

  /// Whether the hunk that is read is an addition, whose lines follow.
  bool _adding = false;

  /// Whether the patch has ended, after which only empty lines may come.
  bool _ended = false;

  /// Takes [line], the line of the patch whose number is [number].
  void take(String line, {required int number}) {
    if (_update case final update?) {
      // In an update only the end of a line is white space to pass over:
      // a line that stays begins with a space.
      if (!_header(line.trimRight(), number)) update.take(line, number);
    } else if (_ended) {
      if (line.trim().isNotEmpty) {
        throw _problem('stands after `$_endPatch`', line, number);
      }
    } else if (!_header(line.trim(), number) &&
        !(_adding && line.startsWith('+'))) {
      throw _problem('is not the header of a hunk', line, number);
    }
  }

  /// Whether [line], the line whose number is [number], is the header of
  /// a hunk, the environment of the patch or its end, which it then takes.
  bool _header(String line, int number) {
    if (line == _endPatch) {
      _endHunk();
      _ended = true;
    } else if (_hunks.isEmpty &&
        _update == null &&
        line.startsWith(_environmentId)) {
      _takeEnvironment(line.substring(_environmentId.length).trim());
    } else if (line.startsWith(_updateFile)) {
      _endHunk();
      _update = _Update(line.substring(_updateFile.length), number);
      _adding = false;
    } else {
      return _simpleHunk(line);
    }
    return true;
  }

  /// Whether [line] is the header of an addition or a removal, which it
  /// then takes.
  bool _simpleHunk(String line) {
    final PatchHunk hunk;
    if (line.startsWith(_addFile)) {
      hunk = AddFileHunk(line.substring(_addFile.length));
    } else if (line.startsWith(_deleteFile)) {
      hunk = DeleteFileHunk(line.substring(_deleteFile.length));
    } else {
      return false;
    }
    _endHunk();
    _hunks.add(hunk);
    _adding = hunk is AddFileHunk;
    return true;
  }

  void _takeEnvironment(String environment) {
    if (environment.isEmpty) {
      throw const FormatException('The patch names an empty environment');
    }
    if (_environment != null) {
      throw const FormatException('The patch names its environment twice');
    }
    _environment = environment;
  }

  void _endHunk() {
    if (_update case final update?) _hunks.add(update.done());
    _update = null;
  }

  /// The patch, once the line that ends it is reached.
  Patch done() {
    _endHunk();
    return Patch._(_environment, _hunks);
  }
}

/// The reading of the lines of an update, from the line after its header.
final class _Update {
  _Update(this._path, this._number);

  final String _path;

  /// The number of the line of the header.
  final int _number;

  String? _movedTo;

  final _chunks = <_Chunk>[];

  /// Takes [line], the line whose number is [number], which is no header
  /// of a hunk.
  void take(String line, int number) {
    final marker = line.trimRight();
    if (_passedOverAtEnd(marker, line, number)) return;
    if (_chunks.isEmpty && _movedTo == null && marker.startsWith(_moveTo)) {
      _movedTo = marker.substring(_moveTo.length);
    } else if (_beginsChunk(marker)) {
      _startChunk(line, number);
    } else if (marker == _endOfFile) {
      _endAtEndOfFile(line, number);
    } else {
      _takeLine(line, number);
    }
  }

  /// Whether [marker], a line without white space at its end, begins a
  /// chunk.
  static bool _beginsChunk(String marker) =>
      marker == _chunk || marker.startsWith(_chunkAfter);

  /// Whether the last chunk has no line yet.
  bool get _lastIsEmpty => _chunks.lastOrNull?.isEmpty ?? false;

  void _startChunk(String line, int number) {
    if (_lastIsEmpty) {
      throw _problem('begins a chunk after one with no line', line, number);
    }
    _chunks.add(_Chunk());
  }

  void _endAtEndOfFile(String line, int number) {
    if (_lastIsEmpty) throw _problem('ends a chunk with no line', line, number);
    _chunks.lastOrNull?.atEnd = true;
  }

  /// Whether [marker], the line [line] without white space at its end, is
  /// an empty line after the end of the file, which is passed over.
  ///
  /// Throws a [FormatException] for any other line after the end of the
  /// file but one that begins a chunk.
  bool _passedOverAtEnd(String marker, String line, int number) {
    if (!(_chunks.lastOrNull?.atEnd ?? false)) return false;
    if (marker.isEmpty) return true;
    if (_beginsChunk(marker)) return false;
    throw _problem('follows `$_endOfFile` and begins no chunk', line, number);
  }

  /// Takes [line], a line that stays, goes or comes, in the last chunk.
  void _takeLine(String line, int number) {
    final kind = line.isEmpty ? ' ' : line[0];
    final text = line.isEmpty ? '' : line.substring(1);
    if (kind != ' ' && kind != '-' && kind != '+') {
      throw _problem('begins with none of a space, `-` and `+`', line, number);
    }
    if (_chunks.isEmpty) _chunks.add(_Chunk());
    final chunk = _chunks.last;
    if (kind != '+') chunk.earlier.add(text);
    if (kind != '-') chunk.later.add(text);
  }

  /// The hunk, once the next hunk or the end of the patch is reached.
  UpdateFileHunk done() {
    if (_chunks.lastOrNull?.isEmpty ?? true) {
      throw FormatException(
        'The update of `$_path` at line $_number of the patch ends with '
        'no line in a chunk',
      );
    }
    return UpdateFileHunk(
      _path,
      movedTo: _movedTo,
      chunks: [for (final chunk in _chunks) chunk.replacement],
    );
  }
}

/// One chunk of an update: the lines of the file it replaces and the lines
/// that replace them.
final class _Chunk {
  final earlier = <String>[];

  final later = <String>[];

  /// Whether the chunk ends at the end of the file.
  bool atEnd = false;

  bool get isEmpty => earlier.isEmpty && later.isEmpty;

  TextReplaced get replacement =>
      TextReplaced(before: _textOf(earlier), after: _textOf(later));

  static String _textOf(List<String> lines) =>
      [for (final line in lines) '$line\n'].join();
}

/// The [FormatException] of [line], the line whose number is [number],
/// which [what] says is wrong.
FormatException _problem(String what, String line, int number) =>
    FormatException('Line $number of the patch, `${line.trim()}`, $what');
