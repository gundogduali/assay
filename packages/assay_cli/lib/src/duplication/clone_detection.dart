import 'dart:math';
import 'dart:typed_data';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/duplication/code_tokens.dart';
import 'package:assay_cli/src/duplication/token_windows.dart';
import 'package:meta/meta.dart';

/// The thresholds of the detection of duplicated code.
@immutable
final class CloneSettings {
  /// Creates the thresholds: a block of at least [minTokens] tokens whose
  /// copies each span at least [minLines] lines and whose run holds at least
  /// [minDistinct] distinct words and [minShapes] distinct shapes.
  const CloneSettings({
    required this.minTokens,
    required this.minLines,
    this.minDistinct = defaultMinDistinct,
    this.minShapes = defaultMinShapes,
  });

  /// The thresholds that [configuration] sets for the check
  /// `duplicated_code`: its `min_tokens` and `min_lines`.
  factory CloneSettings.under(Configuration configuration) {
    final parameters = configuration
        .crossFileCheck(CrossFileCheck.duplicatedCode)
        .parameters;
    return CloneSettings(
      minTokens: parameters.valueOf(CrossFileCheck.minTokens),
      minLines: parameters.valueOf(CrossFileCheck.minLines),
    );
  }

  /// The number of distinct words a block holds at least, unless a caller
  /// says otherwise: a project does not configure it. It keeps out a long
  /// list of data and a long run of the same few widgets, which hold the
  /// same few words over and over.
  static const int defaultMinDistinct = 20;

  /// The number of distinct shapes a block holds at least, unless a caller
  /// says otherwise: a project does not configure it. A shape is a run of
  /// [shapeLength] tokens with every name read as one and the same word, so
  /// that code which repeats one short pattern with other names holds few:
  /// a list of parameters, of fields or of cases, the arguments of a
  /// constructor call that pass on fields of the same names, and what
  /// copies a value field by field, as a `copyWith`, an `==`, a `hashCode`
  /// or a `toJson` does. Two classes of the same fields hold the same such
  /// code, which no function, widget or class can share; real code of a
  /// hundred tokens holds more shapes than that.
  static const int defaultMinShapes = 40;

  /// The number of tokens of a shape.
  static const int shapeLength = 4;

  /// The number of normalised tokens a block holds at least.
  final int minTokens;

  /// The number of lines, from its first to its last, that each copy of a
  /// block spans at least.
  final int minLines;

  /// The number of distinct normalised words the run of a block holds at
  /// least.
  final int minDistinct;

  /// The number of distinct shapes, runs of [shapeLength] tokens with every
  /// name read alike, the run of a block holds at least.
  final int minShapes;

  @override
  bool operator ==(Object other) =>
      other is CloneSettings &&
      other.minTokens == minTokens &&
      other.minLines == minLines &&
      other.minDistinct == minDistinct &&
      other.minShapes == minShapes;

  @override
  int get hashCode => Object.hash(minTokens, minLines, minDistinct, minShapes);

  @override
  String toString() =>
      'at least $minTokens tokens, $minLines lines, $minDistinct distinct '
      'words and $minShapes distinct shapes';
}

/// One copy of a duplicated block: a run of tokens of one file.
@immutable
final class BlockCopy {
  /// Creates the copy from the token at [firstToken] to the one at
  /// [lastToken] of the file at [file].
  const BlockCopy({
    required this.file,
    required this.firstToken,
    required this.lastToken,
  });

  /// The index of the file among the files the detection was given.
  final int file;

  /// The index of the first token of the copy in its file.
  final int firstToken;

  /// The index of the last token of the copy in its file.
  final int lastToken;

  @override
  bool operator ==(Object other) =>
      other is BlockCopy &&
      other.file == file &&
      other.firstToken == firstToken &&
      other.lastToken == lastToken;

  @override
  int get hashCode => Object.hash(file, firstToken, lastToken);

  @override
  String toString() => '$file:$firstToken-$lastToken';
}

/// A duplicated block: a run of at least the threshold of normalised
/// tokens found at two or more places that do not overlap.
@immutable
final class DuplicatedBlock {
  /// Creates the block of [length] tokens found at [copies].
  DuplicatedBlock({required this.length, required List<BlockCopy> copies})
    : copies = List.unmodifiable(copies);

  /// The number of tokens of the run.
  final int length;

  /// The places of the run, in the order of their files, and by their
  /// first tokens in a file.
  final List<BlockCopy> copies;
}

/// The duplicated blocks of [files] under [settings], in the order of the
/// files of their first copies, by the first token of that copy in one
/// file, the longer block first.
///
/// A block is a run of normalised tokens found at two or more places, taken
/// as long as its places agree: at the token after the run some two of them
/// differ, or a file ends, and so they do at the token before it. All the
/// places of one run are the copies of one block, so that three copies of
/// one piece of code are one block of three copies, and a third copy of
/// only the middle of a pair makes a block of its own, of the middles of
/// the two and the third, beside the block of the two.
///
/// The runs are found from the windows of [CloneSettings.minTokens] tokens
/// that occur at more than one place ([WindowClasses]). The places of one
/// class of equal windows are sorted by the tokens that follow the window,
/// so that the places that agree longest are neighbours; each stretch of
/// neighbours that agree on a number of tokens, and agree on more than
/// that with no place outside the stretch, is a run of that length, and a
/// block where the tokens before its places are not all the same. Two
/// copies of one block in one file never overlap: a run that would is cut
/// at the place of its next copy, and left out where that makes it no
/// longer than the run it lies in.
///
/// Left out is a copy that spans fewer than [CloneSettings.minLines] lines,
/// a block whose run holds fewer than [CloneSettings.minDistinct] distinct
/// words or fewer than [CloneSettings.minShapes] distinct shapes, and a
/// block left with fewer than two copies. The blocks found do not depend on
/// the order of [files], which only orders them.
List<DuplicatedBlock> duplicatedBlocksIn(
  List<CodeTokens> files,
  CloneSettings settings,
) {
  final tokens = AllTokens(files);
  final classes = WindowClasses.of(tokens, settings.minTokens);
  final finding = _Finding(tokens, classes, settings);
  for (var index = 0; index < classes.length; index++) {
    finding.findIn(index);
  }
  finding.blocks.sort(_inOrder);
  return finding.blocks;
}

/// The order of the blocks: by the file and the first token of their first
/// copies, the longer block first.
int _inOrder(DuplicatedBlock first, DuplicatedBlock second) {
  final a = first.copies.first;
  final b = second.copies.first;
  if (a.file != b.file) return a.file.compareTo(b.file);
  if (a.firstToken != b.firstToken) {
    return a.firstToken.compareTo(b.firstToken);
  }
  return second.length.compareTo(first.length);
}

/// The blocks of the classes of windows while they are found.
final class _Finding {
  _Finding(this._tokens, this._classes, this._settings)
    : _seen = Int32List(_tokens.words);

  final AllTokens _tokens;
  final WindowClasses _classes;
  final CloneSettings _settings;

  /// The blocks found so far.
  final List<DuplicatedBlock> blocks = [];

  /// The last count of distinct words in which each word was seen.
  final Int32List _seen;
  int _counts = 0;

  /// Finds the blocks whose copies start at the places of the class
  /// [index].
  void findIn(int index) {
    final width = _settings.minTokens;
    final sorted = _classes.placesOf(index).toList()..sort(_byWhatFollows);
    final depths = Int32List(sorted.length);
    for (var at = 1; at < sorted.length; at++) {
      depths[at] = _tokens.agreeing(sorted[at - 1], sorted[at], from: width);
    }
    final differsAt = _whereTheTokensBeforeDiffer(sorted);
    _forEachStretch(depths, (depth, first, last, around) {
      if (differsAt[first] > last) return;
      _addBlock(sorted.sublist(first, last + 1)..sort(), depth, around);
    });
  }

  /// The order of two places of one class by the tokens after their
  /// windows, a file that ends first before; places that agree to the end
  /// of both files by their places.
  int _byWhatFollows(int first, int second) {
    final tokens = _tokens;
    final length = tokens.agreeing(first, second, from: _settings.minTokens);
    final firstEnds = first + length == tokens.endOf(first);
    final secondEnds = second + length == tokens.endOf(second);
    if (firstEnds && secondEnds) return first.compareTo(second);
    if (firstEnds || secondEnds) return firstEnds ? -1 : 1;
    return tokens.ids[first + length].compareTo(tokens.ids[second + length]);
  }

  /// For each of [sorted], places of one class, the index of the first
  /// place after it whose token before differs from its own, or the length
  /// of [sorted] where there is none. The token before a place is known by
  /// the class of the window that starts at it; a place at the start of a
  /// file, or whose window before is in no class, has one of its own.
  Int32List _whereTheTokensBeforeDiffer(List<int> sorted) {
    int before(int place) {
      final file = _tokens.fileOf(place);
      final inClass = _tokens.fileStarts[file] == place
          ? -1
          : _classes.classAt[place - 1];
      return inClass >= 0 ? inClass : ~place;
    }

    final count = sorted.length;
    final differsAt = Int32List(count)..[count - 1] = count;
    for (var at = count - 2; at >= 0; at--) {
      differsAt[at] = before(sorted[at]) != before(sorted[at + 1])
          ? at + 1
          : differsAt[at + 1];
    }
    return differsAt;
  }

  /// Adds the block of the copies at [places], in their order, that agree
  /// on [depth] tokens, inside a stretch that agrees on [around] tokens.
  void _addBlock(List<int> places, int depth, int around) {
    var length = depth;
    for (var at = 1; at < places.length; at++) {
      if (_tokens.fileOf(places[at - 1]) == _tokens.fileOf(places[at])) {
        length = min(length, places[at] - places[at - 1]);
      }
    }
    if (length <= around ||
        !_holdsDistinctWords(places.first, length) ||
        !_holdsDistinctShapes(places.first, length)) {
      return;
    }
    final copies = [for (final place in places) ?_copyAt(place, length)];
    if (copies.length >= 2) {
      blocks.add(DuplicatedBlock(length: length, copies: copies));
    }
  }

  /// The copy of [length] tokens at [place], or `null` where it spans fewer
  /// lines than the threshold.
  BlockCopy? _copyAt(int place, int length) {
    final file = _tokens.fileOf(place);
    final first = place - _tokens.fileStarts[file];
    final last = first + length - 1;
    final tokens = _tokens.files[file];
    final lines = tokens.lastLineOf(last) - tokens.firstLineOf(first) + 1;
    if (lines < _settings.minLines) return null;
    return BlockCopy(file: file, firstToken: first, lastToken: last);
  }

  /// Whether the [length] tokens at [place] hold at least the threshold of
  /// distinct words.
  bool _holdsDistinctWords(int place, int length) {
    final count = ++_counts;
    var distinct = 0;
    for (var at = place; at < place + length; at++) {
      final id = _tokens.ids[at];
      if (_seen[id] == count) continue;
      _seen[id] = count;
      if (++distinct >= _settings.minDistinct) return true;
    }
    return distinct >= _settings.minDistinct;
  }

  /// Whether the [length] tokens at [place] hold at least the threshold of
  /// distinct shapes: each shape the words of [CloneSettings.shapeLength]
  /// tokens in a row, as [_shape] reads them.
  bool _holdsDistinctShapes(int place, int length) {
    if (_settings.minShapes == 0) return true;
    if (length < CloneSettings.shapeLength) return false;
    final shapes = <(int, int, int, int)>{};
    var shape = (0, _shape(place), _shape(place + 1), _shape(place + 2));
    final end = place + length;
    for (var at = place + CloneSettings.shapeLength - 1; at < end; at++) {
      shape = (shape.$2, shape.$3, shape.$4, _shape(at));
      shapes.add(shape);
      if (shapes.length >= _settings.minShapes) return true;
    }
    return shapes.length >= _settings.minShapes;
  }

  /// The word of the token at [place] as a shape reads it: every name the
  /// same, `-1`, and every other word its own number.
  int _shape(int place) {
    final id = _tokens.ids[place];
    return _tokens.isName(id) ? -1 : id;
  }
}

/// Calls [stretch] with each stretch of neighbours of a sorted class that
/// agree on more tokens than any of them with a place outside it: the
/// number of tokens, the first and the last neighbour, and the number of
/// tokens the stretch it lies in agrees on, 0 for the whole class.
/// [depths] gives for each place from the second how many tokens it and
/// the place before it agree on.
void _forEachStretch(
  Int32List depths,
  void Function(int depth, int first, int last, int around) stretch,
) {
  final open = <(int, int)>[(0, 0)];
  for (var at = 1; at <= depths.length; at++) {
    final depth = at < depths.length ? depths[at] : 0;
    var first = at - 1;
    while (depth < open.last.$1) {
      final (deeper, start) = open.removeLast();
      stretch(deeper, start, at - 1, max(depth, open.last.$1));
      first = start;
    }
    if (depth > open.last.$1) open.add((depth, first));
  }
}
