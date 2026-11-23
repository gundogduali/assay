import 'package:assay/assay.dart';
import 'package:assay_cli/src/assets/asset_analysis.dart';
import 'package:assay_cli/src/assets/declared_asset.dart';

/// `oversized_assets`: a declared image file that is larger than the limit
/// for its resolution.
///
/// Every image file is judged on its own: the base file of an asset, which
/// is 1.0x, and each of its variants, each against the limit of its own
/// resolution, which `max_kb` gives; a resolution `max_kb` does not name
/// takes the limit of the nearest lower one it names. The resolutions a
/// project names in `max_kb` keep the default's limits for the others. A file exactly at
/// its limit is not over it. A file is an image when its extension is one
/// of `image_extensions`, compared without regard to case; no other file
/// is judged, however large.
///
/// The size is the size of the file on disk, as the asset inventory holds
/// it: no image is decoded. Both package types are judged.
final class OversizedAssets implements AssetAnalysis {
  /// Creates the check.
  const OversizedAssets();

  /// How to fix a result of the check.
  static const howToFix =
      'Compress the image or store it in a smaller format; if it must stay '
      'this large, raise max_kb for its resolution or add its path to the '
      "check's exclude.";

  /// The resolution of a base file.
  static const _base = 1.0;

  /// The bytes of a kilobyte.
  static const _bytesPerKilobyte = 1000;

  /// The digits of the bytes of a kilobyte.
  static const _digitsOfBytes = 3;

  @override
  AssetCheck get check => AssetCheck.oversizedAssets;

  @override
  Future<List<AssetFinding>> findingsIn(
    AssetFacts facts,
    RuleParameters parameters,
  ) async {
    final limits = parameters.valueOf(AssetCheck.maxKb);
    final images = parameters.valueOf(AssetCheck.imageExtensions);
    return [
      for (final asset in facts.inventory.assets)
        for (final file in _filesOf(asset))
          if (FileExtensionListRuleParameter.hasOneOf(file.path, images))
            ?_findingAt(file, limits),
    ];
  }

  /// Every file of [asset] with its size and resolution: the base file,
  /// where it exists, and each variant.
  static Iterable<AssetVariant> _filesOf(DeclaredAsset asset) => [
    if (asset.size case final size?)
      AssetVariant(path: asset.path, resolution: _base, size: size),
    ...asset.variants,
  ];

  static AssetFinding? _findingAt(AssetVariant file, ResolutionLimits limits) {
    final limit = limits.entryFor(file.resolution);
    if (file.size <= limit.max * _bytesPerKilobyte) return null;
    return AssetFinding(
      path: file.path,
      message: messageFor(file, limit),
      howToFix: howToFix,
    );
  }

  /// What a result of the check on [file] says, whose limit is [limit].
  static String messageFor(AssetVariant file, ResolutionLimit limit) {
    final resolution = ResolutionLimits.nameOf(file.resolution);
    final from = limit.resolution == file.resolution
        ? ''
        : ', the one of ${ResolutionLimits.nameOf(limit.resolution)}';
    return 'The $resolution image is ${_kilobytes(file.size)} kB, over its '
        'limit of ${limit.max} kB$from.';
  }

  /// [bytes] in kilobytes, with as many decimals as it takes and no more
  /// than three: 500001 is `500.001`, 612340 is `612.34`.
  static String _kilobytes(int bytes) {
    final whole = bytes ~/ _bytesPerKilobyte;
    final rest = bytes % _bytesPerKilobyte;
    if (rest == 0) return '$whole';
    final decimals = '$rest'
        .padLeft(_digitsOfBytes, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '$whole.$decimals';
  }
}
