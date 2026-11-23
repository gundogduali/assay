import 'package:assay_cli/src/assets/asset_inventory.dart';
import 'package:assay_cli/src/assets/dart_strings.dart';
import 'package:assay_cli/src/assets/declared_asset.dart';
import 'package:assay_cli/src/engine/opened_file.dart';
import 'package:assay_cli/src/project/project.dart';

/// What the source of a project names that can be the path of one of its
/// assets: the one reading of its Dart files that the asset checks make.
///
/// It reads every Dart file of the project, those in excluded paths, the
/// tests and the generated files among them, each resolved as the engine
/// resolves a file it judges; a file that does not compile is read as far
/// as the analyzer could make it out. A comment names nothing.
///
/// A string constant names its value, wherever it stands; a constant
/// variable that a text is built of stands for its value. In generated
/// code a text names something only through the declaration it lies in:
/// when code that is not generated refers to that declaration, directly
/// or through other generated declarations. So an accessor class that is
/// generated for every asset keeps alive only the assets whose accessors
/// are used. A text built by interpolation, or with `+`, whose constant
/// leading part names a directory, names every path that starts with that
/// part, holds its other constant parts in their order, and ends with its
/// trailing part. The pubspec names every text it holds outside
/// `flutter: assets:`. A path addressed through `packages/<the package's
/// own name>/` names the path behind it. Nothing else is guessed.
final class AssetReferences {
  AssetReferences._(this._exact, this._patterns, {required this.filesRead});

  /// What [shapes] name.
  factory AssetReferences._of(
    List<TextShape> shapes, {
    required int filesRead,
  }) => AssetReferences._(
    {
      for (final shape in shapes)
        if (shape case [final text]) text,
    },
    [
      for (final shape in shapes)
        if (shape.length > 1 && shape.first.contains('/'))
          RegExp('^${shape.map(RegExp.escape).join('.*')}\$', dotAll: true),
    ],
    filesRead: filesRead,
  );

  /// Reads the Dart files of [project], whose package is the one
  /// [inventory] is of.
  static Future<AssetReferences> read(
    Project project,
    AssetInventory inventory,
  ) async {
    final files = [
      for (final path in project.dartFiles()) ?await _stringsOf(project, path),
    ];
    final ownPrefix = switch (inventory.packageName) {
      final name? => 'packages/$name/',
      null => null,
    };
    return AssetReferences._of([
      for (final shape in _liveTexts(files)) _behind(ownPrefix, shape),
      for (final text in inventory.namedInPubspec) [text],
    ], filesRead: files.length);
  }

  /// [shape] with [prefix] taken from its start, where it starts with it.
  static TextShape _behind(String? prefix, TextShape shape) =>
      prefix != null && shape.first.startsWith(prefix)
      ? [shape.first.substring(prefix.length), ...shape.skip(1)]
      : shape;

  /// The texts that are constant as a whole.
  final Set<String> _exact;

  /// The texts with a part that is not constant, each as the paths it can
  /// name.
  final List<RegExp> _patterns;

  /// How many Dart files were read.
  final int filesRead;

  /// Whether the source names [asset]: its base file or one of its
  /// variants.
  bool refersTo(DeclaredAsset asset) => asset.paths.any(_names);

  bool _names(String path) =>
      _exact.contains(path) ||
      _patterns.any((pattern) => pattern.hasMatch(path));

  static Future<DartStrings?> _stringsOf(Project project, String path) async {
    final (:resolved, whyNot: _) = await readFile(
      project,
      path,
      file: project.relativePath(path),
    );
    return resolved == null ? null : DartStrings.of(resolved);
  }

  /// The texts of [files] that name something: every one of a file that is
  /// not generated, and those of the generated declarations that such a
  /// file reaches.
  static Iterable<TextShape> _liveTexts(List<DartStrings> files) {
    final reached = _reachedGenerated(files);
    return [
      for (final file in files)
        for (final (:shape, :declaration) in file.texts)
          if (!file.isGenerated || reached.contains(declaration)) shape,
    ];
  }

  /// The keys of the declarations that the files of [files] that are not
  /// generated refer to, directly or through generated declarations.
  static Set<String> _reachedGenerated(List<DartStrings> files) {
    final generated = <String, Set<String>>{};
    for (final file in files.where((file) => file.isGenerated)) {
      for (final MapEntry(:key, :value) in file.refersTo.entries) {
        if (key != null) (generated[key] ??= {}).addAll(value);
      }
    }
    final reached = <String>{};
    final pending = [
      for (final file in files)
        if (!file.isGenerated) ...file.refersTo.values.expand((keys) => keys),
    ];
    while (pending.isNotEmpty) {
      final key = pending.removeLast();
      if (reached.add(key)) pending.addAll(generated[key] ?? const {});
    }
    return reached;
  }
}
