import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/path_globs.dart';
import 'package:path/path.dart' as p;

/// The excluded paths of a configuration: where no rule judges, and where a
/// single rule is silent.
///
/// Both hosts ask it, so that a file is excluded in one exactly when it is
/// excluded in the other.
final class Exclusions {
  /// Creates the excluded paths of [configuration].
  ///
  /// [pathOf] gives the path of the options file at an address, or `null`
  /// when the address is of no file: the configuration names its files by
  /// address, and its caller is the one who knows where they are.
  /// [isPackageRoot] says whether the directory at an absolute path is the
  /// root of a package, which is one that holds a `pubspec.yaml`; unless it
  /// is given, no directory is. [pathContext] is the path style of that file
  /// system; it is the one of the running platform unless given.
  ///
  /// The path globs of `assay.exclude` and of a rule's `exclude` are read
  /// from the project root, the directory of the project's root options
  /// file, whichever file sets them: a preset's default has to mean the
  /// project's directories. They are read from the root of every package
  /// between the project root and a file as well, so that `test/**` means
  /// the test directory of each package of a pub workspace, and of a package
  /// nested in the project. A file is covered when one of the readings
  /// matches it.
  ///
  /// A path glob of `analyzer.exclude` is relative to the directory of the
  /// file that declares it, as the analyzer reads it.
  Exclusions(
    Configuration configuration, {
    required String? Function(Uri address) pathOf,
    bool Function(String directory)? isPackageRoot,
    p.Context? pathContext,
  }) : _context = pathContext ?? p.context,
       _isPackageRoot = isPackageRoot ?? _noPackageRoot {
    final context = _context;
    PathGlobs? globsBeside(Uri file, List<String> patterns) {
      final path = pathOf(file);
      if (path == null) return null;
      return PathGlobs(
        patterns,
        root: context.dirname(path),
        pathContext: context,
      );
    }

    final root = configuration.optionsFile;
    final analyzerPatterns = <Uri, List<String>>{};
    for (final declared in configuration.analyzerExclude) {
      (analyzerPatterns[declared.file] ??= []).add(declared.pattern);
    }
    _ofAssay = globsBeside(root, configuration.exclude.value);
    _ofTheAnalyzer.addAll([
      for (final MapEntry(key: file, value: patterns)
          in analyzerPatterns.entries)
        ?globsBeside(file, patterns),
    ]);
    for (final rule in configuration.rules) {
      final globs = globsBeside(root, rule.parameters.exclude);
      if (globs != null) _perRule[rule.name] = globs;
    }
  }

  final p.Context _context;
  final bool Function(String directory) _isPackageRoot;

  /// The path globs of `assay.exclude`, relative to the project root, or
  /// `null` when the root options file is at no path.
  PathGlobs? _ofAssay;

  /// The path globs of `analyzer.exclude`, those of each file relative to
  /// its directory.
  final List<PathGlobs> _ofTheAnalyzer = [];

  /// The path globs of each rule's own `exclude`, relative to the project
  /// root.
  final Map<String, PathGlobs> _perRule = {};

  /// The roots of the packages between the project root and each directory
  /// that was asked about, the nearest first.
  final Map<String, List<String>> _packageRoots = {};

  /// Whether no rule judges the file at the absolute [path]: `assay.exclude`
  /// or `analyzer.exclude` covers it.
  bool excludesFile(String path) =>
      _covers(_ofAssay, path) ||
      _ofTheAnalyzer.any((globs) => globs.matches(path));

  /// Whether the rule named [rule] is silent in the file at the absolute
  /// [path]: the rule's own `exclude` covers it.
  bool excludesFileFor(String rule, String path) =>
      _covers(_perRule[rule], path);

  /// Whether [globs], path globs of assay that are relative to the project
  /// root, cover the file at the absolute [path]: read from the project
  /// root, or from the root of a package between the project root and the
  /// file.
  bool _covers(PathGlobs? globs, String path) {
    if (globs == null) return false;
    if (globs.matches(path)) return true;
    return _packageRootsOf(
      _context.dirname(path),
      below: globs.root,
    ).any((root) => globs.matchesFrom(root, path));
  }

  /// The roots of the packages that the directory at [directory] is in and
  /// that lie below the directory [below], the nearest first. [directory]
  /// itself is one of them when it is the root of a package.
  List<String> _packageRootsOf(String directory, {required String below}) {
    if (!_context.isWithin(below, directory)) return const [];
    return _packageRoots[directory] ??= [
      if (_isPackageRoot(directory)) directory,
      ..._packageRootsOf(_context.dirname(directory), below: below),
    ];
  }

  static bool _noPackageRoot(String directory) => false;
}
