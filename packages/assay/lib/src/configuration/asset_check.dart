import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/resolution_limits.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:meta/meta.dart';

/// One of the three asset checks: whole-project checks of the files that a
/// package declares under `flutter: assets:`, run by `assay assets` alone.
///
/// They are a kind of their own. They report and never judge: no result of
/// theirs enters the gate or the baseline, and none fails a command. Each
/// is on under every preset unless an options file switches it off.
enum AssetCheck {
  /// Reports a declared asset that no Dart source of the project refers
  /// to.
  unusedAssets('unused_assets'),

  /// Reports a declared image file that is larger than the size limit.
  oversizedAssets('oversized_assets'),

  /// Reports a declared image that lacks a resolution variant, or a variant
  /// whose base file does not exist.
  missingAssetVariants('missing_asset_variants');

  const AssetCheck(this.key);

  /// The name of the asset check under `assay.assets`.
  final String key;

  /// The largest size of an image, in kilobytes of 1,000 bytes, by the
  /// resolution the image is made for; the base file is 1.0x. A
  /// resolution the map does not name takes the limit of the nearest
  /// lower one it names. A map that an options file writes is laid over
  /// the default resolution by resolution: `{3.0x: 2000}` changes only
  /// the limit of 3.0x.
  static const maxKb = ResolutionLimitsRuleParameter(
    name: 'max_kb',
    defaultValue: ResolutionLimits.of([
      (resolution: 1, max: 500),
      (resolution: 2, max: 1000),
      (resolution: 3, max: 1500),
    ]),
    description:
        'The largest size of an image in kilobytes of 1,000 bytes, by its '
        'resolution.',
  );

  /// The extensions of the files that are images, compared without regard
  /// to case. `oversized_assets` and `missing_asset_variants` each have
  /// their own value of it.
  static const imageExtensions = FileExtensionListRuleParameter(
    name: 'image_extensions',
    defaultValue: ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'wbmp'],
    description: 'The extensions of the files that are images.',
  );

  /// The resolution variants that an image is asked to have, beside its
  /// base file, which is 1.0x.
  static const variants = ResolutionListRuleParameter(
    name: 'variants',
    defaultValue: ['2.0x', '3.0x'],
    description:
        'The resolution variants an image is asked to have beside its base '
        'file.',
  );

  /// The keys the check takes under `assay.assets.<check>`: `enabled` and
  /// `exclude`, which every asset check has, and its own after them. They
  /// are read and compared as the rule parameters of a rule are.
  RuleParameterSchema get parameterSchema => switch (this) {
    oversizedAssets => const RuleParameterSchema([maxKb, imageExtensions]),
    missingAssetVariants => const RuleParameterSchema([
      variants,
      imageExtensions,
    ]),
    unusedAssets => const RuleParameterSchema(),
  };

  /// The asset check whose name is [key], or `null` when none has it.
  static AssetCheck? named(String key) {
    for (final check in values) {
      if (check.key == key) return check;
    }
    return null;
  }
}

/// The configuration in effect for one asset check.
@immutable
final class AssetCheckConfiguration {
  /// Creates the configuration of [check], whose keys in effect are
  /// [parameterValues], each with the file it came from.
  AssetCheckConfiguration({
    required this.check,
    required Map<String, ConfiguredValue<Object>> parameterValues,
  }) : parameterValues = Map.unmodifiable(parameterValues),
       parameters = RuleParameters(check.parameterSchema, {
         for (final MapEntry(:key, :value) in parameterValues.entries)
           key: value.value,
       });

  /// Creates the configuration of [check] that no options file sets: each
  /// key of the check at its default.
  AssetCheckConfiguration.byDefault(AssetCheck check)
    : this(
        check: check,
        parameterValues: {
          for (final parameter in check.parameterSchema.parameters)
            parameter.name: ConfiguredValue(parameter.defaultValue, null),
        },
      );

  /// The asset check.
  final AssetCheck check;

  /// Every key of the check in effect by its name, `enabled` and `exclude`
  /// first, each with the file it came from.
  final Map<String, ConfiguredValue<Object>> parameterValues;

  /// The values of the keys in effect, as the check takes them.
  final RuleParameters parameters;

  /// Whether the check is on. It is on unless an options file switches it
  /// off.
  ConfiguredValue<bool> get enabled =>
      _valueOf(RuleParameterSchema.enabled, parameters.enabled);

  /// The path globs where the check places no result.
  ConfiguredValue<List<String>> get exclude =>
      _valueOf(RuleParameterSchema.exclude, parameters.exclude);

  ConfiguredValue<T> _valueOf<T extends Object>(
    RuleParameter<T> parameter,
    T value,
  ) => ConfiguredValue(value, parameterValues[parameter.name]?.file);
}
