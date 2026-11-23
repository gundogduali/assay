import 'package:meta/meta.dart';

/// One entry of [ResolutionLimits]: the largest whole number for an image
/// of `resolution`, the device pixel ratio the image is made for.
typedef ResolutionLimit = ({double resolution, int max});

/// A whole number above zero for each of some resolutions, such as the
/// largest size of an image of 1.0x, of 2.0x and of 3.0x; a resolution the
/// map does not hold takes the number of the nearest lower one it holds.
///
/// A configuration writes it as a map whose keys are written as Flutter
/// names a resolution directory: a number, perhaps with a decimal point,
/// and `x`, such as `1.0x`, `2x`, `1.5x` or `3.x`. `2x` and `2.0x` are the
/// same resolution.
@immutable
final class ResolutionLimits {
  /// Creates the map of [entries], which are in the order of their
  /// resolutions, the lowest first, each resolution once and above zero,
  /// each number above zero. There is at least one.
  const ResolutionLimits.of(this.entries);

  /// The map of the numbers of [byResolution], which is not empty, in the
  /// order of their resolutions.
  factory ResolutionLimits._ofMap(Map<double, int> byResolution) {
    final resolutions = byResolution.keys.toList()..sort();
    return ResolutionLimits.of(
      List.unmodifiable([
        for (final resolution in resolutions)
          (resolution: resolution, max: byResolution[resolution] ?? 0),
      ]),
    );
  }

  /// The name of a resolution as a key of the map writes it: the whole
  /// key is a number, perhaps with a decimal point, and `x`.
  static final _key = RegExp(r'^(\d+(\.\d*)?)x$');

  /// The map that [raw] is, as a configuration writes it, or `null` when
  /// it is none: a key that is no resolution above zero, a resolution
  /// named twice, a value that is no whole number above zero, an empty
  /// map, or anything that is no map.
  static ResolutionLimits? parse(Object? raw) {
    if (raw is ResolutionLimits) return raw;
    if (raw is! Map<Object?, Object?> || raw.isEmpty) return null;
    final byResolution = <double, int>{};
    for (final MapEntry(:key, :value) in raw.entries) {
      final entry = _entryOf(key, value);
      if (entry == null || byResolution.containsKey(entry.resolution)) {
        return null;
      }
      byResolution[entry.resolution] = entry.max;
    }
    return ResolutionLimits._ofMap(byResolution);
  }

  /// The entry that [key] and [value] are, as a configuration writes them,
  /// or `null` when they are none.
  static ResolutionLimit? _entryOf(Object? key, Object? value) {
    final resolution = key is String ? resolutionNamed(key) : null;
    if (resolution == null || value is! int || value <= 0) return null;
    return (resolution: resolution, max: value);
  }

  /// The numbers by resolution, the lowest resolution first.
  final List<ResolutionLimit> entries;

  /// The number for an image of [resolution]: the one of that resolution,
  /// else the one of the nearest lower resolution the map holds, and the
  /// one of the lowest resolution it holds for a resolution below all of
  /// them.
  int maxFor(double resolution) => entryFor(resolution).max;

  /// The entry whose number an image of [resolution] takes, as [maxFor]
  /// chooses it.
  ResolutionLimit entryFor(double resolution) {
    var chosen = entries.first;
    for (final entry in entries) {
      if (entry.resolution > resolution) break;
      chosen = entry;
    }
    return chosen;
  }

  /// This map with the numbers of [other] in place of its own for the
  /// resolutions [other] holds, and with the resolutions only [other]
  /// holds added.
  ResolutionLimits overriddenBy(ResolutionLimits other) =>
      ResolutionLimits._ofMap({
        for (final entry in [...entries, ...other.entries])
          entry.resolution: entry.max,
      });

  /// The map as a configuration writes it, each resolution as `2.0x`.
  Map<String, int> toJson() => {
    for (final entry in entries) nameOf(entry.resolution): entry.max,
  };

  /// The name of [resolution] as a key of the map writes it: `2.0x`,
  /// `1.5x`.
  static String nameOf(double resolution) => '${resolution}x';

  /// The resolution that [key] names, as a key of the map writes it, or
  /// `null` when it names no resolution above zero: `2x` and `2.0x` name
  /// 2.0, `3.x` names 3.0.
  static double? resolutionNamed(String key) {
    final number = _key.firstMatch(key)?.group(1);
    if (number == null) return null;
    final resolution = double.parse(
      number.endsWith('.') ? '${number}0' : number,
    );
    return resolution > 0 ? resolution : null;
  }

  @override
  bool operator ==(Object other) =>
      other is ResolutionLimits &&
      other.entries.length == entries.length &&
      [
        for (final (index, entry) in entries.indexed)
          other.entries[index] == entry,
      ].every((same) => same);

  @override
  int get hashCode => Object.hashAll(entries);

  @override
  String toString() => [
    for (final entry in entries) '${nameOf(entry.resolution)}: ${entry.max}',
  ].join(', ');
}
