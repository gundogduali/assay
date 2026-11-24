import 'package:assay/assay.dart';
import 'package:assay_cli/src/assets/asset_analysis.dart';
import 'package:assay_cli/src/assets/declared_asset.dart';

/// `unused_assets`: a declared asset that no Dart source of the project
/// names, nor its pubspec outside `flutter: assets:`.
///
/// What names an asset is what [AssetFacts.references] reads: a string
/// constant equal to the path of the asset or of one of its variants, a
/// generated accessor that hand-written code uses, an interpolated path
/// whose constant parts match. An asset is reported once, at its base
/// file, or at its lowest variant where there is no base file.
///
/// Only a package marked `publish_to: none` is judged. The packages that
/// depend on a publishable package can address its assets, and they are
/// not part of the project, so nothing is reported there. Nor is anything
/// reported where it is not known whether the package can be published,
/// as where its pubspec is for a moment not valid YAML or names no
/// package; the run says so.
final class UnusedAssets implements AssetAnalysis {
  /// Creates the check.
  const UnusedAssets();

  /// How to fix a result of the check.
  static const howToFix =
      'Delete the file and its variants if nothing needs them, or add the '
      "path to the check's exclude when it is used in a way the check "
      'cannot see.';

  @override
  AssetCheck get check => AssetCheck.unusedAssets;

  @override
  Future<List<AssetFinding>> findingsIn(
    AssetFacts facts,
    RuleParameters parameters,
  ) async {
    final inventory = facts.inventory;
    if (inventory.isPublishable ||
        inventory.whyTypeIsNotKnown != null ||
        inventory.assets.isEmpty) {
      return const [];
    }
    final references = await facts.references();
    return [
      for (final asset in inventory.assets)
        if (!references.refersTo(asset))
          AssetFinding(
            path: asset.place,
            message: messageFor(asset),
            howToFix: howToFix,
          ),
    ];
  }

  /// What a result of the check on [asset] says.
  static String messageFor(DeclaredAsset asset) {
    final variants = switch (asset.variants.length) {
      0 => '',
      1 => ', nor its variant',
      final count => ', nor any of its $count variants',
    };
    final base = asset.hasBase ? '' : ', which has no base file';
    return 'No Dart source of the project names the asset '
        '`${asset.path}`$base$variants.';
  }
}
