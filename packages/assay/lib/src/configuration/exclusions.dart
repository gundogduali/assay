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
  /// [pathContext] is the path style of that file system; it is the one of
  /// the running platform unless given.
  ///
  /// The path globs of `assay.exclude` and of a rule's `exclude` are relative
  /// to the project root, the directory of the project's root options file,
  /// whichever file sets them: a preset's default has to mean the project's
  /// directories. A path glob of `analyzer.exclude` is relative to the
  /// directory of the file that declares it, as the analyzer reads it.
  Exclusions(
    Configuration configuration, {
    required String? Function(Uri address) pathOf,
    p.Context? pathContext,
  }) {
    final context = pathContext ?? p.context;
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
    _everyRule.addAll([
      ?globsBeside(root, configuration.exclude.value),
      for (final MapEntry(key: file, value: patterns)
          in analyzerPatterns.entries)
        ?globsBeside(file, patterns),
    ]);
    for (final rule in configuration.rules) {
      final globs = globsBeside(root, rule.parameters.exclude);
      if (globs != null) _perRule[rule.name] = globs;
    }
  }

  final List<PathGlobs> _everyRule = [];
  final Map<String, PathGlobs> _perRule = {};

  /// Whether no rule judges the file at the absolute [path]: `assay.exclude`
  /// or `analyzer.exclude` covers it.
  bool excludesFile(String path) =>
      _everyRule.any((globs) => globs.matches(path));

  /// Whether the rule named [rule] is silent in the file at the absolute
  /// [path]: the rule's own `exclude` covers it.
  bool excludesFileFor(String rule, String path) =>
      _perRule[rule]?.matches(path) ?? false;
}
