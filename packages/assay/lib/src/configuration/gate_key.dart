import 'package:assay/src/configuration/closest_name.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/configuration_error.dart';
import 'package:assay/src/configuration/gate_conditions.dart';
import 'package:assay/src/configuration/read_errors.dart';
import 'package:assay/src/configuration/written_values.dart';
import 'package:assay/src/configuration/yaml_content.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:yaml/yaml.dart';

/// What the files of one read set under `assay.gate`: whether the gate
/// fails on advisory violations, and the gate conditions on coverage and on
/// duplication.
///
/// Each file is applied key by key over what the files before it set. An
/// entry in error is reported and not applied.
final class GateKey {
  /// Creates the reading of the `assay.gate` keys of a project; what is
  /// wrong goes to [_errors].
  GateKey(this._errors);

  final ReadErrors _errors;

  static const _coverage = 'coverage';
  static const _duplication = 'duplication';

  /// The keys directly under `assay.gate` that hold a value.
  static const List<RuleParameter<Object>> _directKeys =
      GateConditionsConfiguration.directKeys;

  /// What the files set directly under `assay.gate`, by the name of the
  /// key. An entry in error is never among them.
  final Map<String, ConfiguredValue<Object>> _directValues = {};

  /// The keys under `assay.gate`, each a measure, with the keys of the
  /// conditions on it.
  static const Map<String, List<RuleParameter<Object>>> _keysOf = {
    _coverage: GateConditionsConfiguration.coverageKeys,
    _duplication: GateConditionsConfiguration.duplicationKeys,
  };

  /// What the files set, by the measure and then by the name of the key.
  /// An entry in error is never among them.
  final Map<String, Map<String, ConfiguredValue<Object>>> _values = {};

  /// The gate conditions as the files set them, and else at their default.
  GateConditionsConfiguration get conditions {
    ConfiguredValue<T> coverage<T extends Object>(RuleParameter<T> key) =>
        _valueOf(_coverage, key);
    ConfiguredValue<T> duplication<T extends Object>(RuleParameter<T> key) =>
        _valueOf(_duplication, key);
    return GateConditionsConfiguration(
      failOnAdvisory: _directValueOf(
        GateConditionsConfiguration.failOnAdvisoryKey,
      ),
      minOnNewLines: coverage(GateConditionsConfiguration.minOnNewLinesKey),
      minOverall: coverage(GateConditionsConfiguration.minOverallKey),
      smallChange: coverage(GateConditionsConfiguration.smallChangeKey),
      maxDuplicationOnNewLines: duplication(
        GateConditionsConfiguration.maxOnNewLinesKey,
      ),
      maxDuplicationOverall: duplication(
        GateConditionsConfiguration.maxOverallKey,
      ),
      duplicationSmallChange: duplication(
        GateConditionsConfiguration.duplicationSmallChangeKey,
      ),
    );
  }

  /// Applies [gate], the `assay.gate` key of [file], over what the files
  /// before it set.
  void apply(Uri file, YamlNode gate) {
    final section = _errors.mapAt(file, 'assay.gate', gate);
    if (section == null) return;
    for (final (name, value) in entriesOf(section)) {
      final key = 'assay.gate.$name';
      final direct = _directKeys
          .where((known) => known.name == name)
          .firstOrNull;
      if (direct != null) {
        final set = _errors.valueAt(file, key, value, direct);
        if (set != null) _directValues[name] = set;
        continue;
      }
      final keys = _keysOf[name];
      if (keys != null) {
        _applyConditions(file, name, value, keys);
        continue;
      }
      _errors.report(
        ConfigurationErrorKind.unknownKey,
        file,
        key,
        noKeyNamed(
          name,
          under: 'assay.gate',
          keys: [for (final known in _directKeys) known.name, ..._keysOf.keys],
        ),
      );
    }
  }

  /// Applies [conditions], the conditions on [measure] that [file] writes,
  /// whose keys are [keys].
  void _applyConditions(
    Uri file,
    String measure,
    YamlNode conditions,
    List<RuleParameter<Object>> keys,
  ) {
    final under = 'assay.gate.$measure';
    final section = _errors.mapAt(file, under, conditions);
    if (section == null) return;
    for (final (name, raw) in entriesOf(section)) {
      final key = '$under.$name';
      final kind = keys.where((known) => known.name == name).firstOrNull;
      if (kind == null) {
        _errors.report(
          ConfigurationErrorKind.unknownKey,
          file,
          key,
          noKeyNamed(
            name,
            under: under,
            keys: [for (final known in keys) known.name],
          ),
        );
        continue;
      }
      final value = _errors.valueAt(file, key, raw, kind);
      if (value != null) (_values[measure] ??= {})[name] = value;
    }
  }

  /// The value of [key], a key directly under `assay.gate`, as the files
  /// set it, or its default where none does.
  ConfiguredValue<T> _directValueOf<T extends Object>(RuleParameter<T> key) =>
      _inEffect(_directValues, key);

  /// The value of [key] under [measure] as the files set it, or its default
  /// where none does.
  ConfiguredValue<T> _valueOf<T extends Object>(
    String measure,
    RuleParameter<T> key,
  ) => _inEffect(_values[measure], key);

  /// The value of [key] among [set], the values the files set, or its
  /// default where they hold none. A value set is one that [key] took, so
  /// it takes it again as the kind of value it holds.
  static ConfiguredValue<T> _inEffect<T extends Object>(
    Map<String, ConfiguredValue<Object>>? set,
    RuleParameter<T> key,
  ) {
    if (set?[key.name] case final written?) {
      if (key.parse(written.value) case final value?) {
        return ConfiguredValue(value, written.file);
      }
    }
    return ConfiguredValue(key.defaultValue, null);
  }
}
