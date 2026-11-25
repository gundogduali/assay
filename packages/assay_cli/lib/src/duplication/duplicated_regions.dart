import 'package:assay/assay.dart';
import 'package:assay_cli/src/duplication/clone_detection.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:meta/meta.dart';

/// A place of duplicated code: a range of one file.
@immutable
final class CodePlace {
  /// Creates the place at [range] of the file at [path].
  const CodePlace({required this.path, required this.range});

  /// The file, by the path the detection was given it by.
  final String path;

  /// Where in the file the code is: from its first token to its last.
  final ViolationRange range;

  /// The line, counted from one, that the code starts on.
  int get firstLine => range.startLine;

  /// The line, counted from one, that the code ends on.
  int get lastLine => range.endLine;

  @override
  bool operator ==(Object other) =>
      other is CodePlace && other.path == path && other.range == range;

  @override
  int get hashCode => Object.hash(path, range);

  @override
  String toString() => '$path:$range';
}

/// A duplicated region: a maximal run of lines of one file that copies of
/// duplicated blocks cover, with the other places of the code it holds.
@immutable
final class DuplicatedRegion {
  /// Creates the region at [range], whose code lines are [codeLines] and
  /// whose code is also at [places].
  DuplicatedRegion({
    required this.range,
    required List<int> codeLines,
    required List<CodePlace> places,
  }) : codeLines = List.unmodifiable(codeLines),
       places = List.unmodifiable(places);

  /// Where in its file the region is: from the first token of its first
  /// copy to the last token of the copy that ends last.
  final ViolationRange range;

  /// The code lines of the file in the lines of the region, in order: its
  /// duplicated lines.
  final List<int> codeLines;

  /// The other places of the code of the region: the other copies of each
  /// block with a copy in it, but those inside the region itself and those
  /// inside another of the places, in the order of their paths and lines.
  /// There is at least one.
  final List<CodePlace> places;

  /// The line, counted from one, that the region starts on.
  int get firstLine => range.startLine;

  /// The line, counted from one, that the region ends on.
  int get lastLine => range.endLine;
}

/// The duplicated regions of each of [files], in the same order, that the
/// copies of [blocks] make; [paths] gives the path of each file, in the
/// same order.
///
/// The copies of one file, taken by their first tokens, make one region as
/// long as each shares a line with the copies before it: a copy that
/// shares a line with the region joins it, but where the region holds a
/// copy of the same block already; that one starts a region of its own,
/// unless it lies inside the region whole. So two copies of one block in
/// one file are two regions, and each names the other. The regions of a
/// file are in the order of their first tokens.
List<List<DuplicatedRegion>> duplicatedRegionsIn(
  List<CodeTokens> files,
  List<DuplicatedBlock> blocks, {
  required List<String> paths,
}) {
  final copies = [for (final _ in files) <_Copy>[]];
  for (final (index, block) in blocks.indexed) {
    for (final copy in block.copies) {
      copies[copy.file].add(_Copy(index, copy, files[copy.file]));
    }
  }
  final regions = _Regions(files, blocks, paths);
  return [
    for (final (file, ofFile) in copies.indexed)
      [for (final group in _groupsOf(ofFile)) regions.of(file, group)],
  ];
}

/// The copies of one file in the groups that make its regions.
List<_Group> _groupsOf(List<_Copy> copies) {
  copies.sort(_Copy.inOrder);
  final groups = <_Group>[];
  for (final copy in copies) {
    if (groups.lastOrNull case final group? when group.takes(copy)) {
      group.add(copy);
    } else {
      groups.add(_Group(copy));
    }
  }
  return groups;
}

/// One copy of a block in its file, with its lines.
final class _Copy {
  _Copy(this.block, this.copy, CodeTokens tokens)
    : firstLine = tokens.firstLineOf(copy.firstToken),
      lastLine = tokens.lastLineOf(copy.lastToken);

  /// The index of the block.
  final int block;

  final BlockCopy copy;
  final int firstLine;
  final int lastLine;

  /// The order of the copies of one file: by their first tokens, the
  /// longer first, then by their blocks.
  static int inOrder(_Copy first, _Copy second) {
    final a = first.copy;
    final b = second.copy;
    if (a.firstToken != b.firstToken) {
      return a.firstToken.compareTo(b.firstToken);
    }
    if (a.lastToken != b.lastToken) return b.lastToken.compareTo(a.lastToken);
    return first.block.compareTo(second.block);
  }
}

/// The copies of one region while they are gathered.
final class _Group {
  _Group(_Copy first)
    : firstToken = first.copy.firstToken,
      lastToken = first.copy.lastToken,
      lastLine = first.lastLine,
      blocks = {first.block};

  final int firstToken;
  int lastToken;
  int lastLine;

  /// The blocks with a copy in the region.
  final Set<int> blocks;

  /// Whether [copy], a copy after every one of the region by its first
  /// token, belongs to the region.
  bool takes(_Copy copy) {
    if (holds(copy.copy)) return true;
    return copy.firstLine <= lastLine && !blocks.contains(copy.block);
  }

  /// Whether the region holds [copy], a copy of its file, whole.
  bool holds(BlockCopy copy) =>
      copy.firstToken >= firstToken && copy.lastToken <= lastToken;

  void add(_Copy copy) {
    blocks.add(copy.block);
    if (copy.copy.lastToken > lastToken) lastToken = copy.copy.lastToken;
    if (copy.lastLine > lastLine) lastLine = copy.lastLine;
  }
}

/// The regions of the files, made of the groups of their copies.
final class _Regions {
  _Regions(this._files, this._blocks, this._paths);

  final List<CodeTokens> _files;
  final List<DuplicatedBlock> _blocks;
  final List<String> _paths;

  /// The region of [group], copies of the file at [file].
  DuplicatedRegion of(int file, _Group group) {
    final tokens = _files[file];
    final range = _rangeOf(tokens, group.firstToken, group.lastToken);
    final codeLines = tokens.codeLines;
    var from = 0;
    while (from < codeLines.length && codeLines[from] < range.startLine) {
      from++;
    }
    var to = from;
    while (to < codeLines.length && codeLines[to] <= range.endLine) {
      to++;
    }
    return DuplicatedRegion(
      range: range,
      codeLines: codeLines.sublist(from, to),
      places: _placesOf(file, group),
    );
  }

  /// The other places of the code of [group], copies of the file at
  /// [file].
  List<CodePlace> _placesOf(int file, _Group group) {
    final others = [
      for (final block in group.blocks)
        for (final copy in _blocks[block].copies)
          if (copy.file != file || !group.holds(copy)) copy,
    ]..sort(_outermostFirst);
    final places = <CodePlace>[];
    BlockCopy? outer;
    for (final copy in others) {
      if (outer != null &&
          outer.file == copy.file &&
          copy.lastToken <= outer.lastToken) {
        continue;
      }
      outer = copy;
      final range = _rangeOf(
        _files[copy.file],
        copy.firstToken,
        copy.lastToken,
      );
      places.add(CodePlace(path: _paths[copy.file], range: range));
    }
    return places..sort(_inPathAndLineOrder);
  }

  /// The order of copies by their files and first tokens, the longer
  /// first, so that a copy inside another comes after it.
  static int _outermostFirst(BlockCopy a, BlockCopy b) {
    if (a.file != b.file) return a.file.compareTo(b.file);
    if (a.firstToken != b.firstToken) {
      return a.firstToken.compareTo(b.firstToken);
    }
    return b.lastToken.compareTo(a.lastToken);
  }

  static int _inPathAndLineOrder(CodePlace a, CodePlace b) {
    if (a.path != b.path) return a.path.compareTo(b.path);
    if (a.firstLine != b.firstLine) return a.firstLine.compareTo(b.firstLine);
    return a.range.startColumn.compareTo(b.range.startColumn);
  }

  /// The range of [tokens] from the token at [first] to the one at [last].
  static ViolationRange _rangeOf(CodeTokens tokens, int first, int last) {
    final start = tokens.lines.getLocation(tokens.starts[first]);
    final end = tokens.lines.getLocation(tokens.ends[last]);
    return ViolationRange(
      startLine: start.lineNumber,
      startColumn: start.columnNumber,
      endLine: end.lineNumber,
      endColumn: end.columnNumber,
    );
  }
}
