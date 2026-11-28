import 'package:assay/src/configuration/asset_check.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/cross_file_check.dart';
import 'package:assay/src/configuration/generated_code.dart';
import 'package:assay/src/configuration/path_globs.dart';
import 'package:assay/src/configuration/project_file_check.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The excluded paths of a configuration: where no rule judges, where a
/// single rule is silent, and where a single cross-file check, asset check
/// or project-file check places no result.
///
/// Generated code is excluded as well. The default of `assay.exclude`
/// covers the common generated files by their names; beside it, a Dart
/// file that declares itself generated code in its leading comment is
/// excluded whatever its name (see [declaresGeneratedCode]). That holds
/// whatever the configuration says: it is no path glob, and a project's
/// own `assay.exclude` does not replace it.
///
/// Both hosts ask it, so that a file is excluded in one exactly when it is
/// excluded in the other.
final class Exclusions {
  /// Creates the excluded paths of [configuration].
  ///
  /// [pathOf] gives the path of the options file at an address, or `null`
  /// when the address is of no file: the configuration names its files by
  /// address, and its caller is the one who knows where they are. [files]
  /// answers what the excluded paths ask of the file system the project is
  /// on; unless it is given, no directory is the root of a package and no
  /// file can be read, so that a file declares itself generated code only
  /// by the text a caller of [excludesFile] holds. [pathContext] is the
  /// path style of that file system.
  ///
  /// The path globs of `assay.exclude` and of a rule's `exclude` are read
  /// from the project root, the directory of the project's root options
  /// file, whichever file sets them: a preset's default has to mean the
  /// project's directories. They are read from the directory of the file
  /// that sets them as well, so that a path glob which the options file of
  /// a pub workspace writes from the workspace root means the same files
  /// for a project that is one package of the workspace and includes that
  /// file. And they are read from the root of every package between either
  /// of the two directories and a file, so that `test/**` means the test
  /// directory of each package of a pub workspace, and of a package nested
  /// in the project. A file is covered when one of the readings matches
  /// it.
  ///
  /// A path glob of `analyzer.exclude` is relative to the directory of the
  /// file that declares it, as the analyzer reads it.
  Exclusions(
    Configuration configuration, {
    required String? Function(Uri address) pathOf,
    required p.Context pathContext,
    FileSystemAnswers files = const FileSystemAnswers(),
  }) : _context = pathContext,
       _files = files {
    final context = _context;
    String? directoryOf(Uri? file) {
      final path = file == null ? null : pathOf(file);
      return path == null ? null : context.dirname(path);
    }

    final root = directoryOf(configuration.optionsFile);
    _AssayGlobs? setBy(Uri? file, List<String> patterns) => root == null
        ? null
        : _AssayGlobs(
            PathGlobs(patterns, root: root, pathContext: context),
            readFrom: {root, ?directoryOf(file)},
          );

    final analyzerPatterns = <Uri, List<String>>{};
    for (final declared in configuration.analyzerExclude) {
      (analyzerPatterns[declared.file] ??= []).add(declared.pattern);
    }
    _ofAssay = setBy(configuration.exclude.file, configuration.exclude.value);
    _ofTheAnalyzer.addAll([
      for (final MapEntry(key: file, value: patterns)
          in analyzerPatterns.entries)
        if (directoryOf(file) case final directory?)
          PathGlobs(patterns, root: directory, pathContext: context),
    ]);
    _addOwnExcludes(configuration, setBy);
  }

  /// Adds the `exclude` of each rule, cross-file check, asset check and
  /// project-file check of [configuration], each read as [setBy] reads the
  /// path globs that a file sets.
  void _addOwnExcludes(
    Configuration configuration,
    _AssayGlobs? Function(Uri? file, List<String> patterns) setBy,
  ) {
    for (final rule in configuration.rules) {
      final globs = setBy(
        rule.parameterValues[RuleParameterSchema.exclude.name]?.file,
        rule.parameters.exclude,
      );
      if (globs != null) _perRule[rule.name] = globs;
    }
    for (final configured in configuration.crossFileChecks) {
      final exclude = configured.exclude;
      final globs = setBy(exclude.file, exclude.value);
      if (globs != null) _perCheck[configured.check] = globs;
    }
    for (final configured in configuration.assetChecks) {
      final exclude = configured.exclude;
      final globs = setBy(exclude.file, exclude.value);
      if (globs != null) _perAssetCheck[configured.check] = globs;
    }
    for (final configured in configuration.projectFileChecks) {
      final exclude = configured.exclude;
      if (setBy(exclude.file, exclude.value) case final globs?) {
        _perProjectFileCheck[configured.check] = globs;
      }
    }
  }

  final p.Context _context;
  final FileSystemAnswers _files;

  /// Whether each Dart file whose start was read declares itself generated
  /// code, by its absolute path: several callers ask about the same file.
  final Map<String, bool> _generated = {};

  /// The path globs of `assay.exclude`, or `null` when the root options
  /// file is at no path.
  _AssayGlobs? _ofAssay;

  /// The path globs of `analyzer.exclude`, those of each file relative to
  /// its directory.
  final List<PathGlobs> _ofTheAnalyzer = [];

  /// The path globs of each rule's own `exclude`.
  final Map<String, _AssayGlobs> _perRule = {};

  /// The path globs of each cross-file check's own `exclude`.
  final Map<CrossFileCheck, _AssayGlobs> _perCheck = {};

  /// The path globs of each asset check's own `exclude`.
  final Map<AssetCheck, _AssayGlobs> _perAssetCheck = {};

  /// The path globs of each project-file check's own `exclude`.
  final Map<ProjectFileCheck, _AssayGlobs> _perProjectFileCheck = {};

  /// The roots of the packages between a directory that path globs are
  /// read from and each directory that was asked about, the nearest first:
  /// by the first of the two directories, then by the second.
  final Map<String, Map<String, List<String>>> _packageRoots = {};

  /// Whether no rule judges the file at the absolute [path]: `assay.exclude`
  /// or `analyzer.exclude` covers it, or it is a Dart file that declares
  /// itself generated code in its leading comment (see
  /// [declaresGeneratedCode]).
  ///
  /// [text] is the text of the file where the caller holds it, as the
  /// analyzer host does for the file it analyzes; otherwise the start of
  /// the file is read, once, and only where no path glob covers the file.
  bool excludesFile(String path, {String? text}) =>
      _covers(_ofAssay, path) ||
      _ofTheAnalyzer.any((globs) => globs.matches(path)) ||
      _isGeneratedCode(path, text);

  /// Whether the file at the absolute [path] is a Dart file that declares
  /// itself generated code: by [text], its text, where it is given, and
  /// else by the start of the file.
  bool _isGeneratedCode(String path, String? text) {
    if (_context.extension(path) != '.dart') return false;
    if (text != null) return declaresGeneratedCode(text);
    return _generated[path] ??= switch (_files.leadingTextOf(path)) {
      final start? => declaresGeneratedCode(start),
      null => false,
    };
  }

  /// Whether the rule named [rule] is silent in the file at the absolute
  /// [path]: the rule's own `exclude` covers it.
  bool excludesFileFor(String rule, String path) =>
      _covers(_perRule[rule], path);

  /// Whether [check] places no result in the file at the absolute [path]:
  /// the check's own `exclude` covers it. Its path globs are read as those
  /// of a rule's `exclude` are.
  bool excludesFileForCheck(CrossFileCheck check, String path) =>
      _covers(_perCheck[check], path);

  /// Whether the asset check [check] places no result at the file at the
  /// absolute [path]: the check's own `exclude` covers it. Its path globs
  /// are read as those of a rule's `exclude` are.
  bool excludesFileForAssetCheck(AssetCheck check, String path) =>
      _covers(_perAssetCheck[check], path);

  /// Whether the project-file check [check] places no result in the file
  /// at the absolute [path]: the check's own `exclude` covers it. Its path
  /// globs are read as those of a rule's `exclude` are.
  bool excludesFileForProjectFileCheck(ProjectFileCheck check, String path) =>
      _covers(_perProjectFileCheck[check], path);

  /// Whether [globs], path globs of assay, cover the file at the absolute
  /// [path]: read from one of the directories they are read from, or from
  /// the root of a package between such a directory and the file.
  bool _covers(_AssayGlobs? globs, String path) {
    if (globs == null) return false;
    final directory = _context.dirname(path);
    return globs.readFrom.any(
      (from) =>
          globs.patterns.matchesFrom(from, path) ||
          _packageRootsOf(
            directory,
            below: from,
          ).any((root) => globs.patterns.matchesFrom(root, path)),
    );
  }

  /// The roots of the packages that the directory at [directory] is in and
  /// that lie below the directory [below], the nearest first. [directory]
  /// itself is one of them when it is the root of a package.
  List<String> _packageRootsOf(String directory, {required String below}) {
    if (!_context.isWithin(below, directory)) return const [];
    return (_packageRoots[below] ??= {})[directory] ??= [
      if (_files.isPackageRoot(directory)) directory,
      ..._packageRootsOf(_context.dirname(directory), below: below),
    ];
  }
}

/// What the excluded paths of a project ask of the file system the project
/// is on, each of a directory or a file by its absolute path.
@immutable
final class FileSystemAnswers {
  /// Creates the answers of [isPackageRoot] and [leadingTextOf]. Unless it
  /// is given, the first says of no directory that it is the root of a
  /// package, and the second reads no file.
  const FileSystemAnswers({
    this.isPackageRoot = _noPackageRoot,
    this.leadingTextOf = _noText,
  });

  /// Whether the directory at an absolute path is the root of a package,
  /// which is one that holds a `pubspec.yaml`.
  final bool Function(String directory) isPackageRoot;

  /// The start of the Dart file at an absolute path, as much of it as
  /// [declaresGeneratedCode] reads, or `null` where it cannot be read.
  final String? Function(String path) leadingTextOf;

  static bool _noPackageRoot(String directory) => false;

  static String? _noText(String path) => null;
}

/// Path globs of assay, with the directories they are read from.
final class _AssayGlobs {
  _AssayGlobs(this.patterns, {required this.readFrom});

  /// The path globs.
  final PathGlobs patterns;

  /// The directories the path globs are read from: the project root, and
  /// the directory of the options file that sets them.
  final Set<String> readFrom;
}
