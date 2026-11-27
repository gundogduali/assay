import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/result_violation.dart';

/// A place of code that the grouped view of a rule lists: a file and a
/// stretch of its lines.
final class GroupedPlace {
  GroupedPlace._(this.file, this.firstLine, this.lastLine);

  /// The path of the file relative to the project root.
  final String file;

  /// The first line of the place, counted from one.
  final int firstLine;

  /// The last line of the place.
  final int lastLine;

  /// The listed violations at this place: none for a place that is only
  /// a related place of one, as one is that the baseline knows, one in a
  /// file outside the change, or one past the most related places a
  /// violation holds.
  final List<ResultViolation> violations = [];

  /// How many lines the place has.
  int get size => lastLine - firstLine + 1;

  /// Whether the lines from [first] to [last] of [file] lie inside those
  /// of this place.
  bool holds(String file, int first, int last) =>
      file == this.file && first >= firstLine && last <= lastLine;

  /// The order of places by their files, then by their first lines.
  static int compare(GroupedPlace a, GroupedPlace b) {
    final byFile = a.file.compareTo(b.file);
    return byFile != 0 ? byFile : a.firstLine.compareTo(b.firstLine);
  }
}

/// Places that the violations of one rule connect: each violation with
/// its related places, and through a place that two of them name, both.
final class PlaceGroup {
  PlaceGroup._(List<GroupedPlace> places)
    : places = places..sort(GroupedPlace.compare);

  /// The places of the group, by their files and their first lines.
  final List<GroupedPlace> places;

  /// How many lines the largest place has.
  int get largest => places.fold(
    0,
    (largest, place) => largest > place.size ? largest : place.size,
  );

  /// Whether every place of the group is in one file.
  bool get inOneFile =>
      places.every((place) => place.file == places.first.file);

  /// The order of groups: the one with the largest place first, then by
  /// the path of their first places.
  static int compare(PlaceGroup a, PlaceGroup b) {
    final bySize = b.largest.compareTo(a.largest);
    return bySize != 0
        ? bySize
        : GroupedPlace.compare(a.places.first, b.places.first);
  }
}

/// The groups of the places that [violations], those of one rule that the
/// report lists, and their related places name, in the order of
/// [PlaceGroup.compare].
///
/// A place is a file and a stretch of its lines, and each is listed once
/// in its group, however many violations name it. A related place is the
/// place of a listed violation where it lies inside it, as a copy of
/// duplicated code lies inside the region that holds it; a related place
/// that lies inside no listed one is a place of its own, and one inside
/// another such place of the same file is that place.
List<PlaceGroup> placeGroupsOf(List<ResultViolation> violations) {
  final places = _Places();
  final own = [for (final violation in violations) places.listed(violation)];
  places.addRelated([
    for (final violation in violations) ...violation.relatedPlaces,
  ]);
  final groups = _Union(places.all.length);
  for (final (index, violation) in violations.indexed) {
    for (final related in violation.relatedPlaces) {
      groups.join(own[index], places.of(related));
    }
  }
  return groups.components(places.all).toList()..sort(PlaceGroup.compare);
}

/// The places of the violations of one rule while they are gathered.
final class _Places {
  final all = <GroupedPlace>[];

  /// The number of places that are those of listed violations, which come
  /// first in [all].
  var _listed = 0;

  /// The index of the place of [violation], a listed violation: the place
  /// of another with the same lines, or a new one.
  int listed(ResultViolation violation) {
    final ViolationRange(:startLine, :endLine) = violation.range;
    var index = all.indexWhere(
      (place) =>
          place.file == violation.file &&
          place.firstLine == startLine &&
          place.lastLine == endLine,
    );
    if (index < 0) {
      index = all.length;
      all.add(GroupedPlace._(violation.file, startLine, endLine));
      _listed = all.length;
    }
    all[index].violations.add(violation);
    return index;
  }

  /// Adds the places of [related] that lie inside no listed one: the
  /// largest first, so that one inside another of the same file is that
  /// one.
  void addRelated(List<RelatedPlace> related) {
    final outside = [
      for (final place in related)
        if (_listedHolding(place) < 0) place,
    ]..sort(_largestFirst);
    for (final place in outside) {
      final ViolationRange(:startLine, :endLine) = place.range;
      final holding = all.indexWhere(
        (each) => each.holds(place.file, startLine, endLine),
      );
      if (holding < 0) all.add(GroupedPlace._(place.file, startLine, endLine));
    }
  }

  /// The index of the place that [related] is.
  int of(RelatedPlace related) {
    final listed = _listedHolding(related);
    if (listed >= 0) return listed;
    final ViolationRange(:startLine, :endLine) = related.range;
    return all.indexWhere(
      (place) => place.holds(related.file, startLine, endLine),
    );
  }

  int _listedHolding(RelatedPlace related) {
    final ViolationRange(:startLine, :endLine) = related.range;
    return all
        .take(_listed)
        .toList()
        .indexWhere((place) => place.holds(related.file, startLine, endLine));
  }

  static int _largestFirst(RelatedPlace a, RelatedPlace b) {
    final byFile = a.file.compareTo(b.file);
    if (byFile != 0) return byFile;
    final byStart = a.range.startLine.compareTo(b.range.startLine);
    return byStart != 0 ? byStart : b.range.endLine.compareTo(a.range.endLine);
  }
}

/// The places joined into groups: a forest of their indexes.
final class _Union {
  _Union(int count) : _parent = List.generate(count, (index) => index);

  final List<int> _parent;

  int _root(int index) {
    var root = index;
    while (_parent[root] != root) {
      root = _parent[root];
    }
    return _parent[index] = root;
  }

  void join(int a, int b) => _parent[_root(b)] = _root(a);

  /// The groups that [places], one for each index, make.
  Iterable<PlaceGroup> components(List<GroupedPlace> places) {
    final byRoot = <int, List<GroupedPlace>>{};
    for (final (index, place) in places.indexed) {
      (byRoot[_root(index)] ??= []).add(place);
    }
    return byRoot.values.map(PlaceGroup._);
  }
}
