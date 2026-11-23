import 'package:assay/assay.dart';
import 'package:assay_cli/src/assets/asset_analysis.dart';
import 'package:assay_cli/src/assets/asset_inventory.dart';
import 'package:assay_cli/src/assets/declared_asset.dart';
import 'package:path/path.dart' as p;

/// `missing_asset_variants`: a declared image that lacks a resolution
/// variant it is asked to have, or whose variants have no base file.
///
/// Two kinds of result, one per image however many files it lacks:
///
/// - An image whose directory uses resolution variants, and that lacks one
///   or more of the variants `variants` asks for, 2.0x and 3.0x unless the
///   project chooses others. The result is placed at its base file, or at
///   its lowest variant where there is none, and names every variant it
///   lacks. A directory uses resolution variants when one of its
///   resolution directories holds an image: an image in a directory
///   without one is never asked for variants, so a project that uses none
///   gets no result of this kind. A variant outside the set, such as
///   1.5x, is neither asked for nor reported.
/// - An image that has variants and no base file, whatever their
///   resolutions. The result is placed at its lowest variant and names
///   the base file that does not exist.
///
/// A file is an image when its extension is one of `image_extensions`,
/// compared without regard to case. The check reads names and directory
/// listings only, through the asset inventory: no image is decoded. Both
/// package types are judged.
final class MissingAssetVariants implements AssetAnalysis {
  /// Creates the check.
  const MissingAssetVariants();

  /// How to fix a result of the check, of either kind.
  static const howToFix =
      'Add the files the image lacks: each missing variant in its resolution '
      'directory, and the base file, the 1.0x image by whose path the image '
      "is loaded; or add the image's path to the check's exclude if it is "
      'meant for fewer resolutions.';

  /// The resolution of a base file.
  static const _base = 1.0;

  @override
  AssetCheck get check => AssetCheck.missingAssetVariants;

  @override
  Future<List<AssetFinding>> findingsIn(
    AssetFacts facts,
    RuleParameters parameters,
  ) async {
    final inventory = facts.inventory;
    final images = parameters.valueOf(AssetCheck.imageExtensions);
    final asked = [
      for (final name in parameters.valueOf(AssetCheck.variants))
        ?ResolutionLimits.resolutionNamed(name),
    ];
    return [
      for (final asset in inventory.assets)
        if (FileExtensionListRuleParameter.hasOneOf(asset.path, images))
          ?_findingOn(
            asset,
            _usesVariants(inventory, p.posix.dirname(asset.path), images)
                ? asked
                : const [],
          ),
    ];
  }

  /// Whether an image of [inventory] in [directory] is asked for variants:
  /// whether one of the resolution directories of [directory] holds a file
  /// whose extension is one of [images].
  static bool _usesVariants(
    AssetInventory inventory,
    String directory,
    List<String> images,
  ) => (inventory.resolutionFiles[directory] ?? const []).any(
    (file) => FileExtensionListRuleParameter.hasOneOf(file, images),
  );

  /// The result on [asset], which is asked for the variants of
  /// [resolutions], or `null` when it has its base file and every one of
  /// them.
  static AssetFinding? _findingOn(
    DeclaredAsset asset,
    List<double> resolutions,
  ) {
    final missing = missingOf(asset, resolutions);
    if (asset.hasBase && missing.isEmpty) return null;
    return AssetFinding(
      path: asset.place,
      message: messageFor(asset, missing),
      howToFix: howToFix,
    );
  }

  /// The resolutions of [resolutions] that [asset] has no file of, in
  /// their order; its base file is 1.0x.
  static List<double> missingOf(DeclaredAsset asset, List<double> resolutions) {
    final present = {
      if (asset.hasBase) _base,
      for (final variant in asset.variants) variant.resolution,
    };
    return [
      for (final resolution in resolutions)
        if (!present.contains(resolution)) resolution,
    ];
  }

  /// What a result of the check on [asset] says, which lacks the variants
  /// of [missing].
  static String messageFor(DeclaredAsset asset, List<double> missing) {
    final lacks = missing.isEmpty
        ? ''
        : _listed([
            for (final resolution in missing)
              'no ${ResolutionLimits.nameOf(resolution)}',
          ]);
    if (asset.hasBase) return 'The image has $lacks variant.';
    final count = asset.variants.length;
    final variants = _listed([
      for (final variant in asset.variants)
        ResolutionLimits.nameOf(variant.resolution),
    ]);
    return 'The base file `${asset.path}` of the $variants '
        '${count == 1 ? 'variant' : 'variants'} does not exist'
        '${lacks.isEmpty ? '' : ', and the image has $lacks variant'}.';
  }

  /// [parts] joined as a sentence lists them: `a`, `a and b`,
  /// `a, b and c`.
  static String _listed(List<String> parts) => switch (parts) {
    [] => '',
    [final only] => only,
    [...final others, final last] => '${others.join(', ')} and $last',
  };
}
