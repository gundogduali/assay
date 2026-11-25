import 'dart:typed_data';

import 'package:assay_cli/src/duplication/code_tokens.dart';

/// The tokens of several files one after the other, each token by its
/// place in all of them.
final class AllTokens {
  /// Puts the tokens of [files] one after the other, in their order.
  factory AllTokens(List<CodeTokens> files) {
    final starts = Int32List(files.length + 1);
    for (final (index, file) in files.indexed) {
      starts[index + 1] = starts[index] + file.length;
    }
    final ids = Int32List(starts[files.length]);
    var words = 0;
    for (final (index, file) in files.indexed) {
      ids.setAll(starts[index], file.ids);
      for (final id in file.ids) {
        if (id >= words) words = id + 1;
      }
    }
    final names = Uint8List(words);
    if (files.isNotEmpty) {
      final dictionary = files.first.words;
      for (var id = 0; id < words; id++) {
        if (dictionary.isName(id)) names[id] = 1;
      }
    }
    return AllTokens._(files, ids, starts, words, names);
  }

  AllTokens._(this.files, this.ids, this.fileStarts, this.words, this._names);

  /// The files.
  final List<CodeTokens> files;

  /// The number of the word of every token.
  final Int32List ids;

  /// The place of the first token of each file, and after them the number
  /// of all tokens.
  final Int32List fileStarts;

  /// A number above that of every word.
  final int words;

  /// Of each word, 1 where it is a name ([TokenDictionary.isName]).
  final Uint8List _names;

  /// Whether the word whose number is [id] is a name.
  bool isName(int id) => _names[id] == 1;

  /// The number of all tokens.
  int get length => ids.length;

  /// The index of the file of the token at [place].
  int fileOf(int place) {
    var low = 0;
    var high = files.length - 1;
    while (low < high) {
      final middle = (low + high + 1) >> 1;
      if (fileStarts[middle] <= place) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low;
  }

  /// The place after the last token of the file of the token at [place].
  int endOf(int place) => fileStarts[fileOf(place) + 1];

  /// The number of tokens that the runs at [first] and at [second] agree
  /// on, known to agree on the first [from] of them: they stop agreeing at
  /// a token that differs, or at the end of the file of either.
  int agreeing(int first, int second, {required int from}) {
    final firstEnd = endOf(first);
    final secondEnd = endOf(second);
    var length = from;
    while (first + length < firstEnd &&
        second + length < secondEnd &&
        ids[first + length] == ids[second + length]) {
      length++;
    }
    return length;
  }
}

/// The windows of a number of tokens that occur at more than one place,
/// as classes of equal windows: each window by the place of its first
/// token, every window inside one file.
///
/// A class holds the places whose windows are the same token by token,
/// each in the order of the places. A window that a window of the same
/// class in the same file overlaps, one less than the width before it, is
/// left out of the class, and so is the one after it in such a chain:
/// code that repeats itself at a shift shorter than a window takes part
/// at its first place only, and no two places of one class in one file
/// overlap. A class keeps at least two places.
///
/// The windows are found by a hash rolled over the tokens (64-bit wrapping
/// arithmetic with an odd base, which the Dart VM gives) and grouped by it
/// in a table of open addressing held in typed arrays; the windows of one
/// hash are then compared token by token, so that no two windows that
/// differ share a class.
final class WindowClasses {
  WindowClasses._(this.width, this.places, this.classStarts, this.classAt);

  /// Finds the classes of the windows of [width] tokens of [tokens].
  factory WindowClasses.of(AllTokens tokens, int width) {
    final table = _HashTable.of(tokens, width);
    final building = _Building(tokens, width);
    table.forEachGroup(building.addGroup);
    return WindowClasses._(
      width,
      Int32List.fromList(building.places),
      Int32List.fromList(building.classStarts),
      building.classAt,
    );
  }

  /// The number of tokens of a window.
  final int width;

  /// The places of every class, class by class.
  final Int32List places;

  /// Where the places of each class start in [places], and after them the
  /// number of all places.
  final Int32List classStarts;

  /// The class of the window at each place, where the window is a place of
  /// a class; -1 elsewhere.
  final Int32List classAt;

  /// The number of classes.
  int get length => classStarts.length - 1;

  /// The places of the class [index], in their order.
  Int32List placesOf(int index) =>
      Int32List.sublistView(places, classStarts[index], classStarts[index + 1]);
}

/// The places of the windows by their hashes: for each hash the places
/// whose window has it.
final class _HashTable {
  _HashTable._(this._hashes, this._heads, this._next);

  factory _HashTable.of(AllTokens tokens, int width) {
    var windows = 0;
    for (var file = 0; file < tokens.files.length; file++) {
      final count = tokens.files[file].length - width + 1;
      if (count > 0) windows += count;
    }
    var bits = _fewestBits;
    while ((1 << bits) < 2 * windows) {
      bits++;
    }
    final table = _HashTable._(
      Int64List(tokens.length),
      Int32List(1 << bits)..fillRange(0, 1 << bits, -1),
      Int32List(tokens.length),
    );
    for (var file = 0; file < tokens.files.length; file++) {
      table._addWindowsOf(tokens, file, width, bits);
    }
    return table;
  }

  /// The hash of the window at each place.
  final Int64List _hashes;

  /// The last place added of each slot's hash; -1 in an empty slot.
  final Int32List _heads;

  /// The place added before each place with the same hash; -1 for the
  /// first.
  final Int32List _next;

  /// The fewest bits of the number of a slot: a table has at least 16.
  static const _fewestBits = 4;

  /// The bits of an integer of the Dart VM.
  static const _intBits = 64;

  /// The bits of half an integer of the Dart VM.
  static const _halfBits = 32;

  /// An odd base of the rolled hash: the prime of the 64-bit FNV hash.
  static const _base = 0x100000001B3;

  /// The odd number a hash, its high half folded into its low half, is
  /// multiplied by to pick its slot from the high bits of the product
  /// (multiplicative hashing): 2^32 divided by the golden ratio, made odd.
  static const _spread = 0x9E3779B1;

  void _addWindowsOf(AllTokens tokens, int file, int width, int bits) {
    final start = tokens.fileStarts[file];
    final last = tokens.fileStarts[file + 1] - width;
    if (last < start) return;
    final ids = tokens.ids;
    var highest = 1;
    var hash = 0;
    for (var place = start; place < start + width; place++) {
      hash = hash * _base + ids[place] + 1;
      if (place > start) highest *= _base;
    }
    final outgoing = highest;
    for (var place = start; ; place++) {
      _add(place, hash, bits);
      if (place == last) break;
      hash =
          (hash - (ids[place] + 1) * outgoing) * _base + ids[place + width] + 1;
    }
  }

  void _add(int place, int hash, int bits) {
    final mask = _heads.length - 1;
    var slot = ((hash ^ (hash >>> _halfBits)) * _spread) >>> (_intBits - bits);
    while (true) {
      final head = _heads[slot];
      if (head == -1 || _hashes[head] == hash) {
        _hashes[place] = hash;
        _next[place] = head;
        _heads[slot] = place;
        return;
      }
      slot = (slot + 1) & mask;
    }
  }

  /// Calls [group] with the places of each hash that more than one window
  /// has, in the order of the places.
  void forEachGroup(void Function(List<int> places) group) {
    for (final head in _heads) {
      if (head == -1 || _next[head] == -1) continue;
      final places = <int>[];
      for (var place = head; place != -1; place = _next[place]) {
        places.add(place);
      }
      group(places.reversed.toList());
    }
  }
}

/// The classes of windows while they are found.
final class _Building {
  _Building(this._tokens, this._width)
    : classAt = Int32List(_tokens.length)..fillRange(0, _tokens.length, -1);

  final AllTokens _tokens;
  final int _width;

  final List<int> places = [];
  final List<int> classStarts = [0];
  final Int32List classAt;

  /// Adds the classes of [group], places whose windows have one hash, in
  /// their order.
  void addGroup(List<int> group) {
    final classes = <List<int>>[];
    for (final place in group) {
      final same = classes.where((members) => _sameWindows(members[0], place));
      if (same.firstOrNull case final members?) {
        members.add(place);
      } else {
        classes.add([place]);
      }
    }
    classes.forEach(_addClass);
  }

  bool _sameWindows(int first, int second) {
    final ids = _tokens.ids;
    for (var offset = 0; offset < _width; offset++) {
      if (ids[first + offset] != ids[second + offset]) return false;
    }
    return true;
  }

  /// Adds the class of [members], places of equal windows in their order,
  /// but each place that the one before it overlaps in the same file.
  void _addClass(List<int> members) {
    final kept = [
      for (final (index, place) in members.indexed)
        if (index == 0 || !_overlaps(members[index - 1], place)) place,
    ];
    if (kept.length < 2) return;
    final index = classStarts.length - 1;
    for (final place in kept) {
      classAt[place] = index;
    }
    places.addAll(kept);
    classStarts.add(places.length);
  }

  /// Whether the window at [earlier] overlaps the one at [later], a place
  /// after it, in the same file.
  bool _overlaps(int earlier, int later) =>
      later - earlier < _width &&
      _tokens.fileOf(earlier) == _tokens.fileOf(later);
}
