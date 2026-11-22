import 'package:glob/glob.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// A list of path globs, read relative to one directory.
///
/// Both hosts decide with it whether a file is in an excluded path, so that a
/// path glob means the same in each.
@immutable
final class PathGlobs {
  /// Creates the path globs [patterns], read relative to the directory
  /// [root].
  ///
  /// [pathContext] is the path style of the file system the paths are of; it
  /// is the one of the running platform unless given. A pattern is always
  /// written with forward slashes, and is read by its parts between them,
  /// as the analyzer reads it: a slash at its end changes nothing, so
  /// `lib/legacy/` is `lib/legacy`, the directory and everything below it,
  /// and neither do two slashes in a row. A pattern that is not a glob
  /// matches nothing.
  PathGlobs(
    Iterable<String> patterns, {
    required this.root,
    p.Context? pathContext,
  }) : _pathContext = pathContext ?? p.context,
       _globs = [for (final pattern in patterns) ?_globOf(pattern)];

  /// The directory the path globs are relative to.
  final String root;

  final p.Context _pathContext;
  final List<Glob> _globs;

  /// Whether one of the path globs matches the file at [path], or a
  /// directory between [root] and the file: a path glob that names a
  /// directory covers everything below it, as it does for the analyzer.
  ///
  /// A file outside [root] is never matched.
  bool matches(String path) => matchesFrom(root, path);

  /// Whether the path globs match the file at [path] as [matches] says,
  /// read relative to the directory [from] in place of [root].
  bool matchesFrom(String from, String path) {
    if (_globs.isEmpty || !_pathContext.isWithin(from, path)) return false;
    final segments = _pathContext.split(
      _pathContext.relative(path, from: from),
    );
    for (var length = segments.length; length > 0; length--) {
      final candidate = p.posix.joinAll(segments.take(length));
      if (_globs.any((glob) => glob.matches(candidate))) return true;
    }
    return false;
  }

  static Glob? _globOf(String pattern) {
    try {
      return Glob(p.posix.joinAll(p.posix.split(pattern)), context: p.posix);
    } on FormatException {
      return null;
    }
  }
}
