import 'dart:math' as math;
import 'dart:typed_data';

/// The positions in [now] of the lines that a line diff of [before] and
/// [now] marks inserted, zero-based and in order: the lines of [now] that
/// are not among the longest run of lines the two have in common, in
/// order, that the diff finds. Two lines are the same when their texts
/// are.
///
/// The diff is Myers's, in the refinement that needs memory linear in the
/// number of lines. It first takes off the lines at the start and at the
/// end that the two have in common, and the lines that only one of them
/// holds, which no common run can hold: what is left is then mostly the
/// lines that occur often, such as a closing brace, and it is short in a
/// change of a few places.
///
/// Its time grows with the number of lines times the number of
/// differences, which a change of most lines of a long file into lines it
/// holds elsewhere could make slow. So the middle of a stretch is searched
/// for through at most [_maxDifferences] differences from each end: where
/// the two ways do not meet within them, the stretch is split where the
/// way from its start got furthest, and the diff goes on with the two
/// parts. The time is then at most the number of lines times that limit,
/// and the run in common can come out shorter than the longest there is:
/// that counts more lines inserted than the fewest there could be, never
/// fewer, and only where a stretch holds so many differences.
List<int> insertedLines(List<String> before, List<String> now) {
  final ids = <String, int>{};
  Int32List idsOf(List<String> lines) => Int32List.fromList([
    for (final line in lines) ids.putIfAbsent(line, () => ids.length),
  ]);
  final a = idsOf(before);
  final b = idsOf(now);
  final kept = _keptOf(a, b);
  return [
    for (var position = 0; position < b.length; position++)
      if (kept[position] == 0) position,
  ];
}

/// The most differences that the search for the middle of a stretch goes
/// through from each end before it splits the stretch where it got.
const _maxDifferences = 1000;

/// Which lines of [b] a diff of [a] and [b] keeps: one for a kept line,
/// zero for an inserted one. Each line is the number of its text.
Uint8List _keptOf(Int32List a, Int32List b) {
  final kept = Uint8List(b.length);
  var head = 0;
  while (head < a.length && head < b.length && a[head] == b[head]) {
    kept[head++] = 1;
  }
  var tail = 0;
  while (tail < a.length - head &&
      tail < b.length - head &&
      a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
    tail++;
    kept[b.length - tail] = 1;
  }
  final aMiddle = _positionsHeldByOther(a, b, head: head, tail: tail);
  final bMiddle = _positionsHeldByOther(b, a, head: head, tail: tail);
  final diff = _Myers(
    Int32List.fromList([for (final position in aMiddle) a[position]]),
    Int32List.fromList([for (final position in bMiddle) b[position]]),
  )..align();
  for (final (index, position) in bMiddle.indexed) {
    kept[position] = diff.kept[index];
  }
  return kept;
}

/// The positions of the lines of [lines] between the first [head] and the
/// last [tail] that [other] holds there as well.
List<int> _positionsHeldByOther(
  Int32List lines,
  Int32List other, {
  required int head,
  required int tail,
}) {
  final held = <int>{
    for (var position = head; position < other.length - tail; position++)
      other[position],
  };
  return [
    for (var position = head; position < lines.length - tail; position++)
      if (held.contains(lines[position])) position,
  ];
}

/// How many diagonals a search keeps the furthest points of for a stretch
/// of [n] lines of the first sequence and [m] of the second: those from
/// `-m` to `n`, and one more on each side, which no way reaches and which
/// is read as the neighbour of the outermost.
int _diagonalsAround(int n, int m) {
  final inTheStretch = n + m + 1;
  return inTheStretch + 2;
}

/// A stretch of the two sequences: the lines of the first from `aLo` up to
/// `aHi`, and those of the second from `bLo` up to `bHi`.
typedef _Stretch = ({int aLo, int aHi, int bLo, int bHi});

/// Myers's diff of [_a] and [_b] in linear space: it splits each stretch
/// at a point on a shortest way through it, and goes on with the two parts
/// until each holds lines of one sequence only. Of the second sequence,
/// the lines it went through on the way are kept, and the others are
/// inserted.
final class _Myers {
  _Myers(this._a, this._b)
    : kept = Uint8List(_b.length),
      _forward = Int32List(_diagonalsAround(_a.length, _b.length)),
      _reverse = Int32List(_diagonalsAround(_a.length, _b.length));

  final Int32List _a;
  final Int32List _b;

  /// Which lines of the second sequence the diff keeps: one for a kept
  /// line.
  final Uint8List kept;

  final Int32List _forward;
  final Int32List _reverse;

  /// Finds the lines of the second sequence to keep.
  void align() {
    final stretches = <_Stretch>[
      (aLo: 0, aHi: _a.length, bLo: 0, bHi: _b.length),
    ];
    while (stretches.isNotEmpty) {
      final stretch = _trimmed(stretches.removeLast());
      if (stretch == null) continue;
      final (:x, :y) = _MiddleSearch(this, stretch).split();
      stretches
        ..add((aLo: stretch.aLo, aHi: x, bLo: stretch.bLo, bHi: y))
        ..add((aLo: x, aHi: stretch.aHi, bLo: y, bHi: stretch.bHi));
    }
  }

  /// [stretch] without the lines at its start and at its end that the two
  /// sequences have in common, which are kept; `null` where what is left
  /// holds lines of one sequence only, or none.
  _Stretch? _trimmed(_Stretch stretch) {
    var (:aLo, :aHi, :bLo, :bHi) = stretch;
    while (aLo < aHi && bLo < bHi && _a[aLo] == _b[bLo]) {
      kept[bLo] = 1;
      aLo++;
      bLo++;
    }
    while (aLo < aHi && bLo < bHi && _a[aHi - 1] == _b[bHi - 1]) {
      aHi--;
      bHi--;
      kept[bHi] = 1;
    }
    if (aLo == aHi || bLo == bHi) return null;
    return (aLo: aLo, aHi: aHi, bLo: bLo, bHi: bHi);
  }
}

/// The search for the middle of one stretch, which starts and ends with a
/// difference: from its start and from its end at once, one difference
/// more at each round, until the two ways meet.
///
/// A diagonal `k` holds the points `(x, y)` with `x - y == k`, where `x`
/// counts the lines of the first sequence the way went through and `y`
/// those of the second; going backwards, they count from the end. The
/// furthest `x` the search reaches on a diagonal after as many differences
/// as there were rounds is kept for each, or -1 where it reaches none.
final class _MiddleSearch {
  _MiddleSearch(this._diff, this._stretch)
    : _n = _stretch.aHi - _stretch.aLo,
      _m = _stretch.bHi - _stretch.bLo {
    _diff._forward.fillRange(0, _diagonalsAround(_n, _m), -1);
    _diff._reverse.fillRange(0, _diagonalsAround(_n, _m), -1);
  }

  final _Myers _diff;
  final _Stretch _stretch;
  final int _n;
  final int _m;

  /// Whether the two ways meet in a round of the search from the start:
  /// the shortest way through holds an odd number of differences then.
  bool get _meetGoingForward => (_n - _m).isOdd;

  /// A point on a shortest way through the stretch, other than its start
  /// and its end, in the positions of the two sequences. Where the two ways
  /// do not meet within [_maxDifferences] rounds, it is the point the way
  /// from the start got furthest to, which need not be on a shortest way.
  ({int x, int y}) split() {
    final rounds = math.min((_n + _m + 1) ~/ 2, _maxDifferences);
    for (var d = 0; d <= rounds; d++) {
      if (_forwardRound(d) case final met?) return met;
      if (_reverseRound(d) case final met?) return met;
    }
    return _furthestForward(rounds);
  }

  /// The point that the way from the start got furthest to in round [d],
  /// by the lines of both sequences it went through. It is past the start
  /// after the first round, and short of the end where the ways did not
  /// meet.
  ({int x, int y}) _furthestForward(int d) {
    var furthest = (x: 0, y: 0);
    for (var k = _lowest(d); k <= _highest(d); k += 2) {
      final x = _diff._forward[_index(k)];
      if (x >= 0 && x + x - k > furthest.x + furthest.y) {
        furthest = (x: x, y: x - k);
      }
    }
    return (x: _stretch.aLo + furthest.x, y: _stretch.bLo + furthest.y);
  }

  /// Round [d] of the way from the start: the point where it meets the way
  /// from the end of round `d - 1`, or `null`.
  ({int x, int y})? _forwardRound(int d) {
    final (:aLo, aHi: _, :bLo, bHi: _) = _stretch;
    final a = _diff._a;
    final b = _diff._b;
    for (var k = _lowest(d); k <= _highest(d); k += 2) {
      var x = _entry(_diff._forward, k, d);
      if (x < 0) continue;
      var y = x - k;
      while (x < _n && y < _m && a[aLo + x] == b[bLo + y]) {
        x++;
        y++;
      }
      _diff._forward[_index(k)] = x;
      if (_meetGoingForward && _reached(_diff._reverse, _n - _m - k, _n - x)) {
        return (x: aLo + x, y: bLo + y);
      }
    }
    return null;
  }

  /// Round [d] of the way from the end: where the way from the start of
  /// the same round meets it, the point that way reached, or `null`.
  ({int x, int y})? _reverseRound(int d) {
    final (aLo: _, :aHi, bLo: _, :bHi) = _stretch;
    final a = _diff._a;
    final b = _diff._b;
    for (var k = _lowest(d); k <= _highest(d); k += 2) {
      var x = _entry(_diff._reverse, k, d);
      if (x < 0) continue;
      var y = x - k;
      while (x < _n && y < _m && a[aHi - 1 - x] == b[bHi - 1 - y]) {
        x++;
        y++;
      }
      _diff._reverse[_index(k)] = x;
      final forward = _n - _m - k;
      if (!_meetGoingForward && _reached(_diff._forward, forward, _n - x)) {
        final met = _diff._forward[_index(forward)];
        return (x: _stretch.aLo + met, y: _stretch.bLo + met - forward);
      }
    }
    return null;
  }

  /// Where a way of [d] differences enters the diagonal [k], before the
  /// lines it then has in common: one step on from the furthest point of
  /// a neighbouring diagonal after one difference less, through a line of
  /// either sequence that the stretch holds; -1 where neither neighbour
  /// leads there.
  int _entry(Int32List furthest, int k, int d) {
    if (d == 0) return 0;
    final above = furthest[_index(k + 1)];
    final below = furthest[_index(k - 1)];
    final throughSecond = above >= 0 && above - (k + 1) < _m ? above : -1;
    final throughFirst = below >= 0 && below < _n ? below + 1 : -1;
    final entry = math.max(throughSecond, throughFirst);
    // The diagonal is not reached in this round: nothing of an earlier
    // round stays on it.
    if (entry < 0) furthest[_index(k)] = -1;
    return entry;
  }

  /// The lowest diagonal of round [d]: of the parity of [d], and in the
  /// stretch.
  int _lowest(int d) {
    final lowest = math.max(-d, -_m);
    return (lowest + d).isOdd ? lowest + 1 : lowest;
  }

  /// The highest diagonal of round [d].
  int _highest(int d) {
    final highest = math.min(d, _n);
    return (highest + d).isOdd ? highest - 1 : highest;
  }

  /// Whether the way whose furthest points are [furthest] reaches [x] on
  /// its diagonal [k], or goes past it, [x] counted from where that way
  /// starts: the two ways meet there.
  bool _reached(Int32List furthest, int k, int x) {
    if (k < -_m || k > _n) return false;
    final reached = furthest[_index(k)];
    return reached >= 0 && reached >= x;
  }

  int _index(int k) => k + _m + 1;
}
