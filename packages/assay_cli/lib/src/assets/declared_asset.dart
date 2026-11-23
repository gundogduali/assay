import 'package:meta/meta.dart';

/// One resolution variant of a declared asset: the file of the same name
/// in a resolution directory beside the asset's base file, such as
/// `assets/2.0x/logo.png` beside `assets/logo.png`.
@immutable
final class AssetVariant {
  /// Creates the variant at [path], of [resolution] and [size].
  const AssetVariant({
    required this.path,
    required this.resolution,
    required this.size,
  });

  /// The path of the variant relative to the package root, with forward
  /// slashes.
  final String path;

  /// The device pixel ratio that the name of the variant's directory gives:
  /// 2.0 for `2x/` and for `2.0x/`.
  final double resolution;

  /// The size of the file in bytes.
  final int size;
}

/// One asset that a package declares under `flutter: assets:`, by its base
/// file, with its resolution variants.
@immutable
final class DeclaredAsset {
  /// Creates the asset whose base file is at [path], of [size] bytes or
  /// `null` when the base file does not exist, with [variants].
  DeclaredAsset({
    required this.path,
    required this.size,
    required Iterable<AssetVariant> variants,
  }) : variants = List.unmodifiable(
         <AssetVariant>[...variants]
           ..sort((a, b) => a.resolution.compareTo(b.resolution)),
       );

  /// The path of the base file relative to the package root, with forward
  /// slashes: the path by which the asset is loaded, whether the file
  /// exists or not.
  final String path;

  /// The size of the base file in bytes, or `null` when there is no base
  /// file and only variants exist.
  final int? size;

  /// The resolution variants of the asset, the lowest resolution first.
  final List<AssetVariant> variants;

  /// Whether the base file exists.
  bool get hasBase => size != null;

  /// The file at which a result on the asset as a whole is placed: the base
  /// file, or the variant of the lowest resolution where there is no base
  /// file.
  String get place => hasBase ? path : variants.first.path;

  /// The path of the base file and of every variant.
  Iterable<String> get paths => [
    path,
    for (final variant in variants) variant.path,
  ];
}
