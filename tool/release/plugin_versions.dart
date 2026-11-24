/// The order of the versions of the agent plugin, and the version that
/// `dart tool/plugin_version.dart --bump` raises it to: a greater one.
library;

import 'plugin_checks.dart';

/// The order of the semantic versions [one] and [other]: negative where
/// [one] comes first, zero where they are the same, positive where [other]
/// does. A version with a pre-release comes before the version without
/// it, and the identifiers of a pre-release are compared one by one,
/// numbers as numbers and before any other.
///
/// Throws a [FormatException] where either is not a semantic version.
int compareVersions(String one, String other) {
  final (left, right) = (_versionParts(one), _versionParts(other));
  for (final (index, part) in left.core.indexed) {
    final order = part.compareTo(right.core[index]);
    if (order != 0) return order;
  }
  return switch ((left.pre, right.pre)) {
    (null, null) => 0,
    (null, _) => 1,
    (_, null) => -1,
    (final mine?, final theirs?) => _comparePreReleases(mine, theirs),
  };
}

({List<int> core, List<String>? pre}) _versionParts(String version) {
  if (!versionPattern.hasMatch(version)) {
    throw FormatException('Not a semantic version', version);
  }
  final dash = version.indexOf('-');
  final core = dash < 0 ? version : version.substring(0, dash);
  return (
    core: [for (final part in core.split('.')) int.parse(part)],
    pre: dash < 0 ? null : version.substring(dash + 1).split('.'),
  );
}

int _comparePreReleases(List<String> mine, List<String> theirs) {
  for (final (index, part) in mine.indexed) {
    if (index >= theirs.length) return 1;
    final order = _compareIdentifiers(part, theirs[index]);
    if (order != 0) return order;
  }
  return mine.length.compareTo(theirs.length);
}

int _compareIdentifiers(String one, String other) =>
    switch ((int.tryParse(one), int.tryParse(other))) {
      (final left?, final right?) => left.compareTo(right),
      (_?, null) => -1,
      (null, _?) => 1,
      _ => one.compareTo(other),
    };

/// Why `dart tool/plugin_version.dart --bump` refuses to raise the plugin
/// to [version] from [current], the version its manifest names, or null
/// where it raises it: [version] is a semantic version greater than
/// [current]. A manifest without a version of that form takes any.
String? bumpRefusal(String version, {required Object? current}) {
  if (!versionPattern.hasMatch(version)) {
    return '`$version` is not a semantic version, such as 0.1.0-dev.2.';
  }
  if (current is String &&
      versionPattern.hasMatch(current) &&
      compareVersions(version, current) <= 0) {
    return 'The plugin is at $current, and $version is not greater: a '
        'version that was released is not released again with other files.';
  }
  return null;
}
