import 'dart:convert';

import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/overlay_file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/result_file.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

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
  static const String optionsFileName = OptionsFiles.fileName;

  /// The names of the directories that hold no file of the project, wherever
  /// they are in it: what a tool or a version-control system keeps there is
  /// not the project's source, although it can be Dart code.
  ///
  /// Directly under the project root every directory whose name starts with
  /// a dot is left out, these among them (see [dartFiles]). The names matter
  /// below that, inside a source directory, where a directory whose name
  /// starts with a dot is otherwise source.
  ///
  /// They are the directory of the Dart and Flutter tools, with what code
  /// generators build; a package cache that is kept inside the project; the
  /// Flutter SDK that a version manager links into the project; the links
  /// the Flutter tool makes to the packages of plugins; and the stores of
  /// Git, Mercurial and Subversion.
  static const directoriesOfTools = {
    '.dart_tool',
    '.pub-cache',
    '.fvm',
    '.symlinks',
    '.plugin_symlinks',
    '.git',
    '.hg',
    '.svn',
  };

  /// The absolute, normalized path of the project root.
  final String root;

  final ResourceProvider _provider;

  /// What the analyzer reads the project through: the project's file system,
  /// with a text held in memory over a file for as long as the file is
  /// resolved without its suppressions.
  late final OverlayResourceProvider _analyzed = OverlayResourceProvider(
    _provider,
  );

  /// Counts the texts held over files, so that each has a stamp of its own.
  int _textsHeld = 0;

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
        resourceProvider: _analyzed,
      );

  /// The path of the project root behind every link that leads to it: the
  /// path by which a program that follows links names the root. It is
  /// [root] itself when no link leads to the root, and when the root cannot
  /// be read.
  String get rootBehindLinks {
    try {
      return _provider.getFolder(root).resolveSymbolicLinksSync().path;
    } on FileSystemException {
      return root;
    }
  }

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

  /// The address of the project's root options file: the one the
  /// configuration reader knows it by.
  Uri get optionsFileAddress => _optionsFiles.rootOptionsAddress;

  /// The text of the options file at [address] as it is now, as the
  /// configuration reader is given it: the root options file by its
  /// [optionsFileAddress], or a file that an `include:` names, a `package:`
  /// address resolved as the analyzer resolves it for this project. `null`
  /// when the address is of no file, when there is no such file and when it
  /// cannot be read.
  String? optionsTextOf(Uri address) => _optionsFiles.textOf(address);

  /// The excluded paths of [configuration], a configuration of this project.
  Exclusions exclusionsOf(Configuration configuration) =>
      _optionsFiles.exclusionsOf(configuration);

  /// The version of the `assay_lints` package the project resolves: the
  /// package its preset comes from, and so the version of the analyzer
  /// plugin of its editor, which every preset names in exactly its own
  /// version. It is the version in the pubspec of the package that the
  /// analyzer finds for this project at `package:assay_lints/`, whatever the
  /// package's source is: a version from the package repository, or a path.
  ///
  /// `null` when the project has no `assay_lints` package among its
  /// packages, or when the pubspec of the package cannot be read or states
  /// no version. An `assay` package among the project's packages says
  /// nothing here: a project does not adopt its preset from it.
  String? get resolvedAssayLintsVersion {
    final library = pathOf(Preset.core.address);
    if (library == null) return null;
    // The file is in the package's library directory, directly below the
    // package root.
    final packageRoot = pathContext.dirname(pathContext.dirname(library));
    final pubspec = _provider.getFile(
      pathContext.join(packageRoot, 'pubspec.yaml'),
    );
    try {
      return switch (loadYaml(pubspec.readAsStringSync())) {
        YamlMap(
          value: {'name': Preset.package, 'version': final String version},
        ) =>
          version,
        _ => null,
      };
    } on FileSystemException {
      // No pubspec to read a version from.
      return null;
    } on YamlException {
      // A pubspec that is not YAML states no version.
      return null;
    }
  }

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

  /// The absolute paths of the Dart files of the project, in the order of
  /// their relative paths: every Dart file below the project root, except
  /// in two kinds of directory. One is a directory directly under the
  /// project root whose name starts with a dot, whatever the name is. The
  /// other is one of the [directoriesOfTools], wherever it is.
  ///
  /// A directory directly under the project root whose name starts with a
  /// dot is not a source directory of the project: it is where an editor
  /// keeps its local history, a tool its checkout of an SDK, a person a
  /// scratch area. The Dart files there can be copies of the project's own,
  /// and they are nobody's to fix. A directory whose name starts with a dot
  /// inside a source directory, such as `lib/.impl`, is source like the
  /// files beside it and is listed, and so is a Dart file whose own name
  /// starts with a dot.
  ///
  /// The files are found on the file system and not asked of the analyzer,
  /// for two reasons. The analyzer leaves out what any options file excludes
  /// from analysis, a nested one included, and a nested options file cannot
  /// configure assay. And the analyzer leaves out every file whose name, or
  /// the name of a directory above it, starts with a dot, although such a
  /// file inside a source directory is source of the project like any
  /// other: another file can import it. What the root options file excludes
  /// is taken out by the excluded paths of the configuration, see
  /// [exclusionsOf].
  ///
  /// Here the two hosts differ. The analyzer host reports nothing in a file
  /// that a nested options file excludes from analysis, nothing below a
  /// nested options file that does not carry the rule map, and nothing in a
  /// file that a leading dot hides: the analyzer applies its exclusions and
  /// the rule map itself, by the options file nearest to a file, and does
  /// not analyze what a leading dot hides. On a directory directly under
  /// the project root whose name starts with a dot the two hosts agree:
  /// neither judges it.
  List<String> dartFiles() {
    final files = <String>[];
    _addDartFilesIn(_analyzed.getFolder(root), {}, files);
    return files..sort((a, b) => relativePath(a).compareTo(relativePath(b)));
  }

  /// The absolute paths of the files of the project that are judged under
  /// [configuration], a configuration of this project, in the order of
  /// their relative paths: the [dartFiles] that are in no excluded path.
  ///
  /// It is the one answer to which files assay's engine judges, for a
  /// judgement of the whole project and for the changed files that the gate
  /// keeps at turn end alike.
  List<String> judgedFiles(Configuration configuration) {
    final exclusions = exclusionsOf(configuration);
    return [
      for (final path in dartFiles())
        if (!exclusions.excludesFile(path)) path,
    ];
  }

  /// Whether [file], a path relative to the project root with forward
  /// slashes, is in a directory that holds no file of the project: in a
  /// directory directly under the project root whose name starts with a
  /// dot, or in one of the [directoriesOfTools], wherever it is. No such
  /// file is among the [dartFiles].
  bool isInDirectoryWithoutSource(String file) {
    final parts = p.posix.split(p.posix.normalize(file));
    return parts
        .take(parts.length - 1)
        .indexed
        .any((part) => _holdsNoSource(part.$2, underRoot: part.$1 == 0));
  }

  /// Whether the directory named [name] holds no file of the project;
  /// [underRoot] says whether it is directly under the project root.
  static bool _holdsNoSource(String name, {required bool underRoot}) =>
      directoriesOfTools.contains(name) || (underRoot && name.startsWith('.'));

  /// Adds the Dart files in and below [folder] to [files]. [entered] holds
  /// the directories that led to [folder], each by the path behind every
  /// link, so that a link back to one of them is not followed.
  void _addDartFilesIn(Folder folder, Set<String> entered, List<String> files) {
    final String target;
    final List<Resource> children;
    try {
      target = folder.resolveSymbolicLinksSync().path;
      if (!entered.add(target)) return;
      children = folder.getChildren();
    } on FileSystemException {
      // A directory that cannot be read holds nothing to judge.
      return;
    }
    final isRoot = folder.path == root;
    for (final child in children) {
      if (child is Folder) {
        if (_holdsNoSource(child.shortName, underRoot: isRoot)) continue;
        _addDartFilesIn(child, entered, files);
      } else if (pathContext.extension(child.path) == '.dart') {
        files.add(child.path);
      }
    }
    entered.remove(target);
  }

  /// The resolved compilation unit of the Dart file at the absolute [path].
  ///
  /// Throws a [StateError] when the analyzer cannot resolve the file.
  Future<ResolvedUnitResult> resolve(String path) async {
    final result = await _contextOf(path).currentSession.getResolvedUnit(path);
    if (result is ResolvedUnitResult) return result;
    throw StateError('The analyzer did not resolve $path: $result');
  }

  /// The analyzer's context for the file at the absolute [path]: the one
  /// whose root is nearest above the file.
  ///
  /// The analyzer itself names no context for a file that an options file
  /// excludes from analysis, and resolves the file all the same in the
  /// context it is asked in.
  AnalysisContext _contextOf(String path) {
    AnalysisContext? nearest;
    for (final context in _contexts.contexts) {
      final contextRoot = context.contextRoot.root;
      if (!contextRoot.contains(path)) continue;
      if (nearest == null ||
          nearest.contextRoot.root.path.length < contextRoot.path.length) {
        nearest = context;
      }
    }
    return nearest ?? _rootContext;
  }

  /// The resolved compilation unit of the Dart file at the absolute [path],
  /// resolved without the suppressions of the file, or `null` when the file
  /// has no suppression.
  ///
  /// The analyzer hands out no diagnostic that a suppression of the file
  /// names, and a compile error is such a diagnostic. Its public API has no
  /// way to ask for the diagnostics unfiltered, so the file is resolved from
  /// a text held in memory in which no comment is a suppression any more
  /// (see [withoutSuppressions]). Every place in the result is the same
  /// place in the file. Nothing is written, and the analyzer reads the file
  /// as it is again when this returns.
  ///
  /// Throws a [StateError] when the analyzer cannot resolve the file.
  Future<ResolvedUnitResult?> resolveWithoutSuppressions(String path) async {
    final text = withoutSuppressions(textOf(path));
    if (text == null) return null;
    await _hold(path, text);
    try {
      return await resolve(path);
    } finally {
      await _hold(path, null);
    }
  }

  /// Why the file at the absolute [path] cannot be judged as it is on
  /// disk, or `null` when it can: it cannot be read, or what it holds is
  /// not valid UTF-8.
  ///
  /// The analyzer reads such a file as an empty one that does not exist,
  /// and reports nothing in it; the Dart compiler does not compile it.
  /// Judged like any other file it would be judged with nothing found,
  /// whatever it holds. So it is not judged, and what is returned says
  /// why, in the place of a compile error of the file a result names
  /// [file].
  CompileError? whyNotRead(String path, {required String file}) {
    final List<int> bytes;
    try {
      bytes = _analyzed.getFile(path).readAsBytesSync();
    } on FileSystemException catch (exception) {
      return CompileError.notJudged(
        file: file,
        code: CompileError.fileCannotBeRead,
        message:
            'assay could not judge this file: it cannot be read '
            '(${exception.message}).',
      );
    }
    try {
      utf8.decode(bytes);
      return null;
    } on FormatException catch (exception) {
      final before = bytes.take(exception.offset ?? 0);
      final line = before.where((byte) => byte == _lineFeed).length + 1;
      return CompileError.notJudged(
        file: file,
        code: CompileError.fileIsNotUtf8,
        message:
            'assay could not judge this file: it is not valid UTF-8, at line '
            '$line. The Dart compiler does not compile such a file, and the '
            'analyzer reads it as if it were not there. Save the file as '
            'UTF-8.',
      );
    }
  }

  static const _lineFeed = 0x0A;

  /// The text of the file at the absolute [path]; empty for a file that
  /// cannot be read, as the analyzer takes it. A file that is judged is
  /// never read as empty for that reason: see [whyNotRead].
  String textOf(String path) {
    try {
      return _analyzed.getFile(path).readAsStringSync();
    } on FileSystemException {
      return '';
    }
  }

  /// Makes the analyzer read [text] in place of the file at the absolute
  /// [path], or the file itself again when [text] is `null`.
  Future<void> _hold(String path, String? text) async {
    if (text == null) {
      _analyzed.removeOverlay(path);
    } else {
      _analyzed.setOverlay(
        path,
        content: text,
        modificationStamp: ++_textsHeld,
      );
    }
    // A file of one context can be a file another context reads as well.
    for (final context in _contexts.contexts) {
      context.changeFile(path);
      await context.applyPendingFileChanges();
    }
  }

  /// Releases what the analyzer holds for the project.
  Future<void> dispose() async {
    await _created?.dispose();
    _created = null;
  }

  AnalysisContext get _rootContext => _contexts.contextFor(root);
}
