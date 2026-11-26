import 'package:analyzer/file_system/file_system.dart';
import 'package:path/path.dart' as p;

/// The files of one package as the asset inventory sees them: each by its
/// path relative to the package root, with forward slashes.
///
/// A directory that does not exist or cannot be read holds nothing, and a
/// file that cannot be read has no size.
final class PackageFiles {
  /// Creates the view of the package at the absolute root given, in the
  /// file system given.
  PackageFiles(this._provider, this._root);

  final ResourceProvider _provider;
  final String _root;

  /// The resolution directories directly in each directory asked about.
  final Map<String, List<ResolutionDirectory>> _resolutions = {};

  /// The name of a resolution directory, as Flutter's tool recognises one
  /// when it bundles assets: a number, perhaps with a decimal point, and
  /// `x` at the end of the name, such as `2x`, `2.0x` or `1.5x`. The tool
  /// does not ask the number to start the name, so `icons_3x` is one too.
  static final _resolution = RegExp(r'(\d+(\.\d*)?)x$');

  /// The size in bytes of the file at [path], or `null` when there is no
  /// file there or it cannot be read.
  int? sizeOf(String path) {
    final file = _provider.getFile(_absolute(path));
    try {
      return file.exists ? file.lengthSync : null;
    } on FileSystemException {
      // A file that cannot be read has no size.
      return null;
    }
  }

  /// The files directly in the directory at [directory], in the order of
  /// their paths. A file whose name starts with a dot, such as `.gitkeep`
  /// or `.DS_Store`, is among them only [withDotFiles]: Flutter's tool
  /// bundles such a file of a declared directory, but no asset check judges
  /// one.
  List<String> filesIn(String directory, {bool withDotFiles = false}) => [
    for (final child in _childrenOf(directory))
      if (child is File && (withDotFiles || !child.shortName.startsWith('.')))
        _join(directory, child.shortName),
  ]..sort();

  /// The resolution directories directly in the directory at [directory],
  /// each with the device pixel ratio its name gives.
  List<ResolutionDirectory> resolutionsIn(String directory) =>
      _resolutions[directory] ??= [
        for (final child in _childrenOf(directory))
          if (child is Folder)
            if (_resolution.firstMatch(child.shortName) case final match?)
              (
                path: _join(directory, child.shortName),
                resolution: _ratioOf(match.group(1) ?? ''),
              ),
      ];

  /// The path of the base file that the file at [path] is a variant of,
  /// when it lies in a resolution directory; `null` when it does not.
  String? baseOf(String path) {
    final directory = p.posix.dirname(path);
    if (!_resolution.hasMatch(p.posix.basename(directory))) return null;
    return _join(p.posix.dirname(directory), p.posix.basename(path));
  }

  List<Resource> _childrenOf(String directory) {
    try {
      return _provider.getFolder(_absolute(directory)).getChildren();
    } on FileSystemException {
      // A directory that cannot be read holds nothing.
      return const [];
    }
  }

  String _absolute(String path) => _provider.pathContext.normalize(
    _provider.pathContext.joinAll([_root, ...p.posix.split(path)]),
  );

  static String _join(String directory, String name) =>
      p.posix.normalize(p.posix.join(directory, name));

  /// The ratio that [number], the number in the name of a resolution
  /// directory, stands for; `3.` stands for 3.0.
  static double _ratioOf(String number) =>
      double.tryParse(number) ?? double.tryParse('${number}0') ?? 1;
}

/// A resolution directory: its path relative to the package root, and the
/// device pixel ratio its name gives.
typedef ResolutionDirectory = ({String path, double resolution});
