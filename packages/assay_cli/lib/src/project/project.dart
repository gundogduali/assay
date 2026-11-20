import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay/assay.dart';
import 'package:path/path.dart' as p;

/// The project a command works on: one analysis root, the directory the
/// command runs in, with the analyzer library's view of it.
///
/// It is the one place of the command-line host that knows where files are:
/// it resolves the addresses the configuration reader asks for, and resolves
/// Dart files through the analyzer library's public API.
final class Project {
  /// Creates the project at the directory [root].
  ///
  /// [resourceProvider] is the file system the project is read from; it is
  /// the one on disk unless given.
  Project(String root, {ResourceProvider? resourceProvider})
    : this._(root, resourceProvider ?? PhysicalResourceProvider.INSTANCE);

  Project._(String root, this._provider)
    : root = _provider.pathContext.normalize(
        _provider.pathContext.absolute(root),
      );

  /// The name of the options file that configures a project.
  static const optionsFileName = OptionsFiles.fileName;

  /// The absolute, normalized path of the project root.
  final String root;

  final ResourceProvider _provider;

  /// The options files of the project, read as the analyzer host reads
  /// them. A `package:` address is resolved as the analyzer resolves it for
  /// this project.
  late final OptionsFiles _optionsFiles = OptionsFiles(
    rootOptionsFile: optionsFile,
    resourceProvider: _provider,
    packageFileOf: (address) =>
        _rootContext.currentSession.uriConverter.uriToPath(address),
  );

  /// The analyzer's contexts for the project, created when first needed.
  AnalysisContextCollection? _created;

  AnalysisContextCollection get _contexts =>
      _created ??= AnalysisContextCollection(
        includedPaths: [root],
        resourceProvider: _provider,
      );

  /// The path style of the project's file system.
  p.Context get pathContext => _provider.pathContext;

  /// The absolute path of the project's root options file.
  String get optionsFile => pathContext.join(root, optionsFileName);

  /// The configuration of the project, checked against [rules].
  ///
  /// The reader is given the root options file and every file its `include:`
  /// chain reaches; a `package:` address is resolved as the analyzer resolves
  /// it for this project. A project with no root options file is read as one
  /// with an empty file.
  Configuration readConfiguration(RuleRegistry rules) =>
      _optionsFiles.readConfiguration(rules);

  /// The excluded paths of [configuration], a configuration of this project.
  Exclusions exclusionsOf(Configuration configuration) =>
      _optionsFiles.exclusionsOf(configuration);

  /// The path of the file at [address], or `null` when the address is of no
  /// file: a `package:` address of a package the project does not have, or an
  /// address that is neither of a package nor of a file.
  String? pathOf(Uri address) => _optionsFiles.pathOf(address);

  /// The options file at [address] as a result and `config` name it: by its
  /// path relative to the project root, with forward slashes, or by its
  /// address when the file is outside the project.
  String nameOf(Uri address) {
    final path = pathOf(address);
    return path != null && contains(path) ? relativePath(path) : '$address';
  }

  /// The absolute, normalized path of [path], a path that is absolute or
  /// relative to the project root.
  String absolutePath(String path) =>
      pathContext.normalize(pathContext.join(root, path));

  /// Whether the absolute [path] is the project root or inside it.
  bool contains(String path) =>
      path == root || pathContext.isWithin(root, path);

  /// Whether there is a file or a directory at the absolute [path].
  bool exists(String path) => _provider.getResource(path).exists;

  /// The path of the file at the absolute [path] relative to the project
  /// root, with forward slashes: the form a result names a file in.
  String relativePath(String path) => p.posix.joinAll(
    pathContext.split(pathContext.relative(path, from: root)),
  );

  /// The absolute paths of the Dart files the analyzer analyzes in the
  /// project, in the order of their relative paths. The analyzer leaves out
  /// what `analyzer.exclude` covers and what is in a directory whose name
  /// starts with a dot.
  List<String> dartFiles() {
    final files = <String>{
      for (final context in _contexts.contexts)
        for (final file in context.contextRoot.analyzedFiles())
          if (pathContext.extension(file) == '.dart') file,
    };
    return files.toList()
      ..sort((a, b) => relativePath(a).compareTo(relativePath(b)));
  }

  /// The resolved compilation unit of the Dart file at the absolute [path].
  ///
  /// Throws a [StateError] when the analyzer cannot resolve the file.
  Future<ResolvedUnitResult> resolve(String path) async {
    final result = await _contexts
        .contextFor(path)
        .currentSession
        .getResolvedUnit(path);
    if (result is ResolvedUnitResult) return result;
    throw StateError('The analyzer did not resolve $path: $result');
  }

  /// Releases what the analyzer holds for the project.
  Future<void> dispose() async {
    await _created?.dispose();
    _created = null;
  }

  AnalysisContext get _rootContext => _contexts.contextFor(root);
}
