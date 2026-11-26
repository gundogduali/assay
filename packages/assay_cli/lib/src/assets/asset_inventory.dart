import 'package:analyzer/file_system/file_system.dart';
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay_cli/src/assets/declared_asset.dart';
import 'package:assay_cli/src/assets/package_files.dart';
import 'package:assay_cli/src/cross_file/packages.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The assets that the package at the project root declares under
/// `flutter: assets:` in its `pubspec.yaml`, read the way Flutter's tool
/// reads that list when it bundles them: the one inventory that the asset
/// checks share, read once for a run.
///
/// An entry that ends with `/` names a directory, and declares the files
/// lying directly in it but those whose name starts with a dot, which
/// Flutter's tool bundles as well and no asset check judges; any other
/// entry names a file. An entry written as a map is read by its `path`.
/// The file of the same name in a resolution directory beside a base file,
/// such as `2.0x/logo.png` beside `logo.png`, is a variant of that base and
/// not an asset of its own; a variant whose base file is not declared, or
/// does not exist, is recorded as a variant without its base. An entry of
/// another package's asset, `packages/<package>/…`, declares nothing of
/// this package, and an entry that names nothing on disk declares nothing.
///
/// The fonts under `flutter: fonts:` are no assets here.
@immutable
final class AssetInventory {
  /// Creates the inventory of the package named [packageName].
  AssetInventory({
    required this.packageName,
    required this.isPublishable,
    required Iterable<DeclaredAsset> assets,
    required Set<String> namedInPubspec,
    this.whyTypeIsNotKnown,
    this.whyAssetsAreNotKnown,
    Map<String, List<String>> resolutionFiles = const {},
    Iterable<String> directories = const [],
  }) : assets = List.unmodifiable(assets),
       namedInPubspec = Set.unmodifiable(namedInPubspec),
       resolutionFiles = Map.unmodifiable(resolutionFiles),
       directories = List.unmodifiable(directories);

  /// Reads the inventory of the package at the root of [project], whose
  /// files are read through [provider], the file system on disk unless
  /// given. A package with no `pubspec.yaml`, with none that can be read as
  /// YAML, with no `flutter:` section or no `assets:` list declares no
  /// asset.
  factory AssetInventory.read(Project project, {ResourceProvider? provider}) {
    final pubspec = project.pathContext.join(project.root, 'pubspec.yaml');
    final document = project.exists(pubspec)
        ? _yamlOf(project.textOf(pubspec))
        : null;
    final files = PackageFiles(
      provider ?? PhysicalResourceProvider.INSTANCE,
      project.root,
    );
    final reading = _Reading(files)..readEntries(_assetEntriesOf(document));
    final package = ProjectPackages(project).packageOf(pubspec);
    return AssetInventory(
      packageName: _nameOf(document),
      isPublishable: package?.isPublishable ?? true,
      whyTypeIsNotKnown: package?.whyTypeIsNotKnown,
      whyAssetsAreNotKnown: project.exists(pubspec)
          ? _whyNoListIn(document)
          : null,
      assets: reading.assets(),
      namedInPubspec: {..._namedOutsideAssets(document)},
      resolutionFiles: reading.resolutionFiles(),
      directories: reading.directories,
    );
  }

  /// The name of the package, or `null` when its pubspec names none.
  final String? packageName;

  /// Whether the package can be published, by the policy the cross-file
  /// checks follow: one marked `publish_to: none` cannot, and every other
  /// one can. The packages that depend on a publishable package can address
  /// its assets.
  final bool isPublishable;

  /// What makes it not known whether the package can be published, by the
  /// policy the cross-file checks follow: what is wrong with its pubspec,
  /// such as that it is not valid YAML. `null` where it is known, and where
  /// there is no pubspec.
  final String? whyTypeIsNotKnown;

  /// What makes it not known which assets the package declares: what is
  /// wrong with its pubspec, that it is not valid YAML or holds no YAML
  /// map, so that no list of assets can be read from it. `null` where it
  /// is known, also that the package declares none, and where there is no
  /// pubspec.
  final String? whyAssetsAreNotKnown;

  /// The declared assets, in the order of the paths of their base files.
  final List<DeclaredAsset> assets;

  /// Every text that the pubspec holds outside `flutter: assets:`, such as
  /// the path to an image that a tool configured there reads.
  final Set<String> namedInPubspec;

  /// The files lying in the resolution directories of each directory that
  /// holds the base file of an asset, by the path of that directory: for
  /// `assets/`, the files of `assets/2.0x/` and `assets/icons_3x/`, whether
  /// they are variants of a declared asset or not. A directory without a
  /// resolution directory holds none.
  final Map<String, List<String>> resolutionFiles;

  /// The directories that the entries ending with `/` declare, each by its
  /// path relative to the package root with no `/` at its end, in the
  /// order of the entries: those that name a directory inside the package,
  /// whether it exists or not.
  final List<String> directories;

  static YamlNode? _yamlOf(String text) {
    try {
      return loadYamlNode(text);
    } on YamlException {
      // A pubspec that is not YAML declares nothing.
      return null;
    }
  }

  /// What keeps [document], a pubspec as it is read, from saying which
  /// assets its package declares, or `null` where nothing does.
  static String? _whyNoListIn(YamlNode? document) => switch (document) {
    null => 'is not valid YAML',
    YamlMap() => null,
    _ => 'holds no YAML map',
  };

  static String? _nameOf(YamlNode? document) => switch (document) {
    YamlMap(value: {'name': final String name}) => name,
    _ => null,
  };

  static List<String> _assetEntriesOf(YamlNode? document) => switch (document) {
    YamlMap(
      value: {'flutter': YamlMap(value: {'assets': final YamlList list})},
    ) =>
      [
        for (final entry in list.value)
          ?switch (entry) {
            final String path => path,
            {'path': final String path} => path,
            _ => null,
          },
      ],
    _ => const [],
  };

  /// Every text of [document], a pubspec, outside `flutter: assets:`.
  static List<String> _namedOutsideAssets(YamlNode? document) =>
      switch (document) {
        YamlMap(:final nodes) => [
          for (final MapEntry(:key, :value) in nodes.entries)
            ...'$key' == 'flutter'
                ? _flutterOutsideAssets(value)
                : _textsOf(value),
        ],
        _ => const [],
      };

  /// Every text of [flutter], the `flutter:` section of a pubspec, outside
  /// its `assets:` list.
  static Iterable<String> _flutterOutsideAssets(YamlNode flutter) =>
      switch (flutter) {
        YamlMap(:final nodes) => [
          for (final MapEntry(:key, :value) in nodes.entries)
            if ('$key' != 'assets') ..._textsOf(value),
        ],
        _ => _textsOf(flutter),
      };

  /// Every text of [node], a part of a YAML document.
  static Iterable<String> _textsOf(YamlNode node) => switch (node) {
    YamlScalar(value: final String text) => [text],
    YamlList(:final nodes) => nodes.expand(_textsOf),
    YamlMap(:final nodes) => nodes.values.expand(_textsOf),
    _ => const [],
  };
}

/// The reading of the entries of one `flutter: assets:` list.
final class _Reading {
  _Reading(this._files);

  final PackageFiles _files;

  /// The declared files, each by its path: those that a file entry names,
  /// whether they exist or not, and those directly in a declared directory.
  final Set<String> _declared = {};

  /// The base files of the assets, each with nothing yet: the declared
  /// files that are not variants, and the bases of the variants.
  final Set<String> _bases = {};

  /// The declared directories, in the order of their entries.
  final List<String> directories = [];

  /// Reads [entries], the entries of the list as they are written.
  void readEntries(List<String> entries) {
    for (final written in entries) {
      final path = _pathOf(written);
      if (path == null) continue;
      if (path.endsWith('/')) {
        final directory = p.posix.normalize(path);
        directories.add(directory);
        _declared.addAll(_files.filesIn(directory));
      } else if (!path.startsWith('packages/') || _files.sizeOf(path) != null) {
        _declared.add(p.posix.normalize(path));
      }
    }
    for (final file in _declared) {
      _bases.add(_files.baseOf(file) ?? file);
    }
    directories.forEach(_addVariantsWithoutBaseIn);
  }

  /// The assets of the entries read, in the order of their base paths. A
  /// base with neither its file nor a variant is none.
  List<DeclaredAsset> assets() => [
    for (final base in [..._bases]..sort()) ?_assetAt(base),
  ];

  /// The files in the resolution directories of each directory that holds
  /// a base of the entries read, by the path of that directory.
  Map<String, List<String>> resolutionFiles() => {
    for (final directory in {for (final base in _bases) p.posix.dirname(base)})
      directory: [
        for (final resolution in _files.resolutionsIn(directory))
          ..._files.filesIn(resolution.path),
      ],
  };

  /// Adds the bases of the variants in the resolution directories of
  /// [directory], a declared directory, whose base files it does not hold.
  void _addVariantsWithoutBaseIn(String directory) {
    for (final resolution in _files.resolutionsIn(directory)) {
      for (final variant in _files.filesIn(resolution.path)) {
        _bases.add(_join(directory, p.posix.basename(variant)));
      }
    }
  }

  DeclaredAsset? _assetAt(String base) {
    final size = _declared.contains(base) ? _files.sizeOf(base) : null;
    final name = p.posix.basename(base);
    final variants = [
      for (final resolution in _files.resolutionsIn(p.posix.dirname(base)))
        if (_files.sizeOf(_join(resolution.path, name)) case final of?)
          AssetVariant(
            path: _join(resolution.path, name),
            resolution: resolution.resolution,
            size: of,
          ),
    ];
    if (size == null && variants.isEmpty) return null;
    return DeclaredAsset(path: base, size: size, variants: variants);
  }

  static String _join(String directory, String name) =>
      p.posix.normalize(p.posix.join(directory, name));

  /// The path that the entry [written] names, as Flutter's tool reads it:
  /// as an address, with what is escaped in it decoded. `null` for an
  /// entry that is no address, and for one that names no path inside the
  /// package: an absolute path, which Flutter's tool refuses, or one that
  /// leads out of the package root.
  static String? _pathOf(String written) {
    final String path;
    try {
      path = Uri.decodeFull(Uri.parse(written).path);
    } on FormatException {
      // Flutter's tool rejects such an entry; it declares nothing.
      return null;
    }
    if (p.posix.isAbsolute(path)) return null;
    final normalized = p.posix.normalize(path);
    return normalized == '..' || normalized.startsWith('../') ? null : path;
  }
}
