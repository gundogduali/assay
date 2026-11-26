import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:assay/assay.dart';
import 'package:assay_cli/src/assets/asset_inventory.dart';
import 'package:assay_cli/src/assets/package_files.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:meta/meta.dart';

/// One file of the package at the project root that goes out with it: its
/// path relative to the package root, with forward slashes, and its size.
@immutable
final class ShippedFile {
  /// Creates the file at [path], of [size] bytes.
  const ShippedFile(this.path, this.size);

  /// The path of the file relative to the package root, with forward
  /// slashes.
  final String path;

  /// The size of the file in bytes.
  final int size;
}

/// The files that the package at the project root ships, as
/// `secret_in_shipped_file` reads them: its `pubspec.yaml`, which goes into
/// version control and into a published package, and every file that
/// Flutter's tool bundles from its `flutter: assets:` list.
///
/// Those are the declared assets of the asset inventory, each base file and
/// each resolution variant, and the files whose name starts with a dot in
/// a declared directory, such as `assets/config/.env`: the tool bundles
/// every file lying directly in a declared directory, but the asset
/// inventory leaves dot files out, so that no asset check judges a
/// `.gitkeep`. A directory below a declared one, and a directory not
/// declared, ships nothing.
abstract final class ShippedFiles {
  /// The shipped files of the package at the root of [project], in the
  /// order of their paths. A file that is not there, or cannot be read, is
  /// none; a project with no pubspec ships nothing, and one whose pubspec
  /// says nothing of what ships, as [read] tells, the pubspec alone.
  static List<ShippedFile> of(Project project) => read(project).files;

  /// The shipped files of the package at the root of [project], as [of]
  /// lists them, and why the files that ship are not known where the
  /// pubspec cannot say: that it is not valid YAML or holds no YAML map.
  static ({List<ShippedFile> files, String? whyNotKnown}) read(
    Project project,
  ) {
    final files = PackageFiles(PhysicalResourceProvider.INSTANCE, project.root);
    if (files.sizeOf(pubspec) == null) {
      return (files: const [], whyNotKnown: null);
    }
    final inventory = AssetInventory.read(project);
    final paths = {
      pubspec,
      for (final asset in inventory.assets) ...[
        if (asset.hasBase) asset.path,
        for (final variant in asset.variants) variant.path,
      ],
      for (final directory in inventory.directories)
        ...files.filesIn(directory, withDotFiles: true),
    };
    return (
      files: [
        for (final path in [...paths]..sort())
          if (files.sizeOf(path) case final size?) ShippedFile(path, size),
      ],
      whyNotKnown: inventory.whyAssetsAreNotKnown,
    );
  }

  /// The paths of the shipped files of [project] whose text the check of
  /// the shipped files reads, in their order: every one but an image, a
  /// font and a file larger than [largestRead]. A change of another one
  /// changes nothing the check finds.
  static List<String> readPathsOf(Project project) => [
    for (final file in of(project))
      if (file.size <= largestRead &&
          ShippedFormat.of(file.path) != ShippedFormat.media)
        file.path,
  ];

  /// Whether [configuration] switches `secret_in_shipped_file` on, the one
  /// check that reads the shipped files: where it is off, no shipped file
  /// is listed for a mark or a gate, and git is asked of none.
  static bool areJudgedUnder(Configuration configuration) => configuration
      .projectFileCheck(ProjectFileCheck.secretInShippedFile)
      .enabled
      .value;

  /// The size of the largest text file the check of the shipped files
  /// reads: 1 MB.
  static const int largestRead = 1000 * 1000;

  /// The path of the pubspec, which declares the assets and so says which
  /// files ship.
  static const pubspec = 'pubspec.yaml';
}

/// How `secret_in_shipped_file` reads a shipped file, by its name.
enum ShippedFormat {
  /// The pubspec, a YAML file whose sections of dependencies name
  /// packages.
  pubspec,

  /// An image or a font, by its extension: the image extensions of the
  /// asset checks, `ttf` and `otf`. It is not read.
  media,

  /// A key store: `.jks`, `.keystore`, `.p12` or `.pfx`. It is a secret as
  /// a whole.
  keyStore,

  /// A file of keys: `.pem` or `.key`, which holds a private key or a
  /// certificate.
  keyFile,

  /// A file of lines of `KEY=value`: `.env`, `.env.<name>`, `<name>.env`,
  /// `.properties` or `.ini`.
  keyValueLines,

  /// A JSON file: `.json`, or `.arb`, a file of translations.
  json,

  /// A YAML file: `.yaml` or `.yml`.
  yaml,

  /// Any other file, a text but for its first bytes saying otherwise.
  text;

  /// The format of the file at [path], a path relative to the package root
  /// with forward slashes.
  static ShippedFormat of(String path) {
    if (path == 'pubspec.yaml') return pubspec;
    final name = path.substring(path.lastIndexOf('/') + 1).toLowerCase();
    if (name == '.env' || name.startsWith('.env.')) return keyValueLines;
    final dot = name.lastIndexOf('.');
    final extension = dot > 0 ? name.substring(dot + 1) : '';
    return _byExtension[extension] ??
        (_media.contains(extension) ? media : text);
  }

  /// The formats that an extension gives.
  static const Map<String, ShippedFormat> _byExtension = {
    'jks': keyStore,
    'keystore': keyStore,
    'p12': keyStore,
    'pfx': keyStore,
    'pem': keyFile,
    'key': keyFile,
    'env': keyValueLines,
    'properties': keyValueLines,
    'ini': keyValueLines,
    'json': json,
    'arb': json,
    'yaml': yaml,
    'yml': yaml,
  };

  /// The extensions of images and fonts.
  static final Set<String> _media = {
    ...AssetCheck.imageExtensions.defaultValue,
    'ttf',
    'otf',
  };
}
