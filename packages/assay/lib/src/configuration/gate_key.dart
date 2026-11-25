import 'package:assay/src/configuration/closest_name.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/configuration_error.dart';
import 'package:assay/src/configuration/gate_conditions.dart';
import 'package:assay/src/configuration/read_errors.dart';
import 'package:assay/src/configuration/yaml_content.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:yaml/yaml.dart';

/// What the files of one read set under `assay.gate`: the gate conditions.
///
/// Each file is applied key by key over what the files before it set. An
/// entry in error is reported and not applied.
final class GateKey {
  /// Creates the reading of the `assay.gate` keys of a project; what is
  /// wrong goes to [_errors].
  GateKey(this._errors);

  final ReadErrors _errors;

  static const _coverage = 'coverage';
  static const PercentRuleParameter _minOnNewLinesKey =
      GateConditionsConfiguration.minOnNewLinesKey;
  static const PercentRuleParameter _minOverallKey =
      GateConditionsConfiguration.minOverallKey;
  static const WholeNumberRuleParameter _smallChangeKey =
      GateConditionsConfiguration.smallChangeKey;

  GateConditionsConfiguration _conditions = const GateConditionsConfiguration();

  /// The gate conditions as the files set them, and else at their default.
  GateConditionsConfiguration get conditions => _conditions;

  /// Applies [gate], the `assay.gate` key of [file], over what the files
  /// before it set.
  void apply(Uri file, YamlNode gate) {
    final section = _mapAt(file, 'assay.gate', gate);
    if (section == null) return;
    for (final (name, value) in entriesOf(section)) {
      if (name == _coverage) {
        _applyCoverage(file, value);
        continue;
      }
      _errors.report(
        ConfigurationErrorKind.unknownKey,
        file,
        'assay.gate.$name',
        noKeyNamed(name, under: 'assay.gate', keys: const [_coverage]),
      );
    }
  }

  void _applyCoverage(Uri file, YamlNode coverage) {
    final section = _mapAt(file, 'assay.gate.$_coverage', coverage);
    if (section == null) return;
    for (final (name, raw) in entriesOf(section)) {
      final key = 'assay.gate.$_coverage.$name';
      final was = _conditions;
      if (name == _minOnNewLinesKey.name) {
        final value = _valueAt(file, key, raw, _minOnNewLinesKey);
        _conditions = _with(was, minOnNewLines: value);
      } else if (name == _minOverallKey.name) {
        final value = _valueAt(file, key, raw, _minOverallKey);
        _conditions = _with(was, minOverall: value);
      } else if (name == _smallChangeKey.name) {
        final value = _valueAt(file, key, raw, _smallChangeKey);
        _conditions = _with(was, smallChange: value);
      } else {
        _errors.report(
          ConfigurationErrorKind.unknownKey,
          file,
          key,
          noKeyNamed(
            name,
            under: 'assay.gate.$_coverage',
            keys: [
              for (final known in GateConditionsConfiguration.coverageKeys)
                known.name,
            ],
          ),
        );
      }
    }
  }

  /// [conditions] with each value given in place of its own.
  static GateConditionsConfiguration _with(
    GateConditionsConfiguration conditions, {
    ConfiguredValue<Threshold>? minOnNewLines,
    ConfiguredValue<Threshold>? minOverall,
    ConfiguredValue<int>? smallChange,
  }) => GateConditionsConfiguration(
    minOnNewLines: minOnNewLines ?? conditions.minOnNewLines,
    minOverall: minOverall ?? conditions.minOverall,
    smallChange: smallChange ?? conditions.smallChange,
  );

  /// The value written at [key] of [file] as [kind] takes it, or `null`
  /// when it is not one [kind] takes, which is an error.
  ConfiguredValue<T>? _valueAt<T extends Object>(
    Uri file,
    String key,
    YamlNode raw,
    RuleParameter<T> kind,
  ) {
    final value = kind.parse(plain(raw));
    if (value != null) return ConfiguredValue(value, file);
    _errors.wrongType(file, key, kind.valueKind);
    return null;
  }

  /// The map written at [key] of [file], or `null` when nothing is written
  /// there, or when what is written there is not a map, which is an error.
  YamlMap? _mapAt(Uri file, String key, YamlNode node) {
    if (node.value == null) return null;
    if (node is YamlMap) return node;
    _errors.wrongType(file, key, 'a map');
    return null;
  }
}
