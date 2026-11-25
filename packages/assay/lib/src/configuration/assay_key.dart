import 'package:assay/src/configuration/asset_check.dart';
import 'package:assay/src/configuration/closest_name.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/configuration_error.dart';
import 'package:assay/src/configuration/gate_conditions.dart';
import 'package:assay/src/configuration/gate_key.dart';
import 'package:assay/src/configuration/plugin_entries.dart';
import 'package:assay/src/configuration/read_errors.dart';
import 'package:assay/src/configuration/yaml_content.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_registry.dart';
import 'package:yaml/yaml.dart';

/// The two kinds of value that `enabled` and `exclude` take wherever the
/// `assay:` key has them: for a rule, for a cross-file check, and
/// `assay.exclude` itself.
const BoolRuleParameter _enabled = RuleParameterSchema.enabled;
const StringListRuleParameter _excludeList = RuleParameterSchema.exclude;

/// What the files of one read set under the top-level `assay:` key: the
/// excluded paths, the rule parameters of each rule, the cross-file checks,
/// the asset checks and the gate conditions.
///
/// Each file is applied key by key over what the files before it set. An
/// entry in error is reported and not applied.
final class AssayKey {
  /// Creates the reading of the `assay:` keys of a project. [_rules] holds
  /// the known rules, and what is wrong goes to [_errors].
  AssayKey(this._rules, this._errors) : _gate = GateKey(_errors);

  final RuleRegistry _rules;
  final ReadErrors _errors;

  /// What the files set under `assay.gate`.
  final GateKey _gate;

  /// The rule parameters that the files set, by rule name and then by the
  /// name of the rule parameter. An entry in error is never among them.
  final Map<String, Map<String, ConfiguredValue<Object>>> _ruleValues = {};

  ConfiguredValue<List<String>> _exclude = const ConfiguredValue(
    defaultExcludePatterns,
    null,
  );

  /// What the files set for the cross-file checks.
  final Map<CrossFileCheck, ConfiguredValue<bool>> _checkEnabled = {};
  final Map<CrossFileCheck, ConfiguredValue<List<String>>> _checkExclude = {};

  /// What the files set for the asset checks, by check and then by the
  /// name of the key. An entry in error is never among them.
  final Map<AssetCheck, Map<String, ConfiguredValue<Object>>> _assetValues = {};

  /// The excluded paths of `assay.exclude`, or the default ones when no
  /// file sets them.
  ConfiguredValue<List<String>> get exclude => _exclude;

  /// The configuration of every cross-file check, in the order of the
  /// checks.
  List<CrossFileCheckConfiguration> get crossFileChecks => List.unmodifiable([
    for (final check in CrossFileCheck.values)
      CrossFileCheckConfiguration(
        check: check,
        enabled:
            _checkEnabled[check] ??
            ConfiguredValue(_enabled.defaultValue, null),
        exclude:
            _checkExclude[check] ??
            ConfiguredValue(_excludeList.defaultValue, null),
      ),
  ]);

  /// The configuration of every asset check, in the order of the checks:
  /// each key of a check as a file sets it, or its default.
  List<AssetCheckConfiguration> get assetChecks => List.unmodifiable([
    for (final check in AssetCheck.values)
      AssetCheckConfiguration(
        check: check,
        parameterValues: {
          for (final parameter in check.parameterSchema.parameters)
            parameter.name:
                _assetValues[check]?[parameter.name] ??
                ConfiguredValue(parameter.defaultValue, null),
        },
      ),
  ]);

  /// The gate conditions as the files set them, and else at their default.
  GateConditionsConfiguration get gateConditions => _gate.conditions;

  /// Applies the `assay:` key of [file] key by key over what the files
  /// before it set. An entry in error is reported and not applied.
  void apply(Uri file, YamlNode? assay) {
    final section = _sectionAt(file, 'assay', assay);
    if (section == null) return;
    for (final (key, value) in entriesOf(section)) {
      switch (key) {
        case 'exclude':
          _exclude =
              _valueAt(file, 'assay.exclude', value, _excludeList) ?? _exclude;
        case 'rules':
          _applyRules(file, value);
        case 'cross_file':
          _applyCrossFile(file, value);
        case 'assets':
          _applyAssets(file, value);
        case 'gate':
          _gate.apply(file, value);
        default:
          _errors.report(
            ConfigurationErrorKind.unknownKey,
            file,
            'assay.$key',
            'The `assay:` key has no key `$key`. Its keys are `exclude`, '
                '`rules`, `cross_file`, `assets` and `gate`.',
          );
      }
    }
  }

  void _applyRules(Uri file, YamlNode rules) {
    final section = _sectionAt(file, 'assay.rules', rules);
    if (section == null) return;
    for (final (name, value) in entriesOf(section)) {
      final key = 'assay.rules.$name';
      final rule = _rules.find(name);
      if (rule == null) {
        _errors.report(
          ConfigurationErrorKind.unknownRule,
          file,
          key,
          noRuleNamed(name, _rules),
        );
        continue;
      }
      if (value case YamlScalar(value: final bool enabled)) {
        (_ruleValues[rule.name] ??= {})[_enabled.name] = ConfiguredValue(
          enabled,
          file,
        );
        continue;
      }
      final parameters = _entryAt(file, key, value);
      if (parameters == null) continue;
      for (final (parameterName, raw) in entriesOf(parameters)) {
        _applyRuleParameter(file, rule, parameterName, raw);
      }
    }
  }

  void _applyRuleParameter(Uri file, Rule rule, String name, YamlNode raw) {
    final key = 'assay.rules.${rule.name}.$name';
    final parameter = rule.parameterSchema.find(name);
    if (parameter == null) {
      _errors.report(
        ConfigurationErrorKind.unknownRuleParameter,
        file,
        key,
        'The rule `${rule.name}` has no rule parameter named `$name`.',
      );
      return;
    }
    final value = _valueAt(file, key, raw, parameter);
    if (value != null) _setIn(_ruleValues[rule.name] ??= {}, parameter, value);
  }

  void _applyCrossFile(Uri file, YamlNode checks) {
    final section = _sectionAt(file, 'assay.cross_file', checks);
    if (section == null) return;
    for (final (name, value) in entriesOf(section)) {
      final key = 'assay.cross_file.$name';
      final check = CrossFileCheck.values
          .where((check) => check.key == name)
          .firstOrNull;
      if (check == null) {
        _errors.report(
          ConfigurationErrorKind.unknownCrossFileCheck,
          file,
          key,
          noCrossFileCheckNamed(name),
        );
        continue;
      }
      if (value case YamlScalar(value: final bool enabled)) {
        _checkEnabled[check] = ConfiguredValue(enabled, file);
        continue;
      }
      final entries = _entryAt(file, key, value);
      if (entries == null) continue;
      for (final (entry, raw) in entriesOf(entries)) {
        _applyCrossFileEntry(file, check, entry, raw);
      }
    }
  }

  void _applyCrossFileEntry(
    Uri file,
    CrossFileCheck check,
    String entry,
    YamlNode raw,
  ) {
    final key = 'assay.cross_file.${check.key}.$entry';
    if (entry == _enabled.name) {
      final enabled = _valueAt(file, key, raw, _enabled);
      if (enabled != null) _checkEnabled[check] = enabled;
    } else if (entry == _excludeList.name) {
      final exclude = _valueAt(file, key, raw, _excludeList);
      if (exclude != null) _checkExclude[check] = exclude;
    } else {
      _errors.report(
        ConfigurationErrorKind.unknownKey,
        file,
        key,
        'A cross-file check has no key `$entry`. Its keys are `enabled` and '
        '`exclude`.',
      );
    }
  }

  void _applyAssets(Uri file, YamlNode checks) {
    final section = _sectionAt(file, 'assay.assets', checks);
    if (section == null) return;
    for (final (name, value) in entriesOf(section)) {
      final key = 'assay.assets.$name';
      final check = AssetCheck.named(name);
      if (check == null) {
        _errors.report(
          ConfigurationErrorKind.unknownAssetCheck,
          file,
          key,
          noAssetCheckNamed(name),
        );
        continue;
      }
      if (value case YamlScalar(value: final bool enabled)) {
        (_assetValues[check] ??= {})[_enabled.name] = ConfiguredValue(
          enabled,
          file,
        );
        continue;
      }
      final entries = _entryAt(file, key, value);
      if (entries == null) continue;
      for (final (entry, raw) in entriesOf(entries)) {
        _applyAssetEntry(file, check, entry, raw);
      }
    }
  }

  void _applyAssetEntry(
    Uri file,
    AssetCheck check,
    String entry,
    YamlNode raw,
  ) {
    final key = 'assay.assets.${check.key}.$entry';
    final schema = check.parameterSchema;
    final parameter = schema.find(entry);
    if (parameter == null) {
      final [...others, last] = [
        for (final known in schema.parameters) '`${known.name}`',
      ];
      _errors.report(
        ConfigurationErrorKind.unknownKey,
        file,
        key,
        'The asset check `${check.key}` has no key `$entry`. Its keys are '
        '${others.join(', ')} and $last.',
      );
      return;
    }
    final value = _valueAt(file, key, raw, parameter);
    if (value != null) _setIn(_assetValues[check] ??= {}, parameter, value);
  }

  /// Sets [parameter] in [values] to [written], laid over what [values]
  /// holds for it, or over its default, as the kind of [parameter] lays a
  /// written value; a part that [written] sets has its file.
  static void _setIn(
    Map<String, ConfiguredValue<Object>> values,
    RuleParameter<Object> parameter,
    ConfiguredValue<Object> written,
  ) {
    final earlier =
        values[parameter.name] ?? ConfiguredValue(parameter.defaultValue, null);
    final parts = parameter.partsOf(written.value)?.keys ?? const <String>[];
    values[parameter.name] = ConfiguredValue(
      parameter.over(earlier.value, written.value),
      written.file,
      fileOfPart: Map.unmodifiable({
        ...earlier.fileOfPart,
        for (final part in parts) part: ?written.file,
      }),
    );
  }

  /// The value written at [key] of [file] as [kind] takes it, or `null`
  /// when it is of the wrong type, which is an error.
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
  YamlMap? _sectionAt(Uri file, String key, YamlNode? node) {
    if (node == null || node.value == null) return null;
    if (node is YamlMap) return node;
    _errors.wrongType(file, key, 'a map');
    return null;
  }

  /// The map written for one rule, one cross-file check or one asset check
  /// at [key] of [file]. Such an entry is a map, or the short form `true`
  /// or `false`, which the caller has already taken; anything else is an
  /// error.
  YamlMap? _entryAt(Uri file, String key, YamlNode node) {
    if (node.value == null) return null;
    if (node is YamlMap) return node;
    _errors.wrongType(file, key, 'a map, `true` or `false`');
    return null;
  }

  /// The configuration of [rule] as the files set it, under [entry], the
  /// `plugins.assay` entry in effect, if there is one.
  RuleConfiguration ruleConfiguration(Rule rule, PluginEntry? entry) {
    final schema = rule.parameterSchema;
    final set = _ruleValues[rule.name] ?? const {};
    final values = <String, ConfiguredValue<Object>>{
      for (final parameter in schema.parameters)
        parameter.name:
            set[parameter.name] ??
            ConfiguredValue(parameter.defaultValue, null),
    };
    return RuleConfiguration(
      name: rule.name,
      state: _stateOf(rule, entry, set[_enabled.name]),
      parameters: RuleParameters(schema, {
        for (final MapEntry(:key, :value) in values.entries) key: value.value,
      }),
      parameterValues: Map.unmodifiable(values),
    );
  }

  /// Whether [rule] judges the project under [entry], the `plugins.assay`
  /// entry in effect. [enabled] is the common rule parameter `enabled` as a
  /// file sets it, if one does.
  ConfiguredValue<RuleState> _stateOf(
    Rule rule,
    PluginEntry? entry,
    ConfiguredValue<Object>? enabled,
  ) {
    if (entry == null) {
      return const ConfiguredValue(RuleState.notSwitchedOn, null);
    }
    if (entry.switchesOn(rule.name)) {
      return enabled?.value == false
          ? ConfiguredValue(RuleState.switchedOff, enabled?.file)
          : ConfiguredValue(RuleState.on, entry.file);
    }
    final file = enabled?.file;
    if (enabled?.value == true && file != null) {
      _reportNotInPreset(rule, entry, file);
    }
    return ConfiguredValue(RuleState.notSwitchedOn, entry.file);
  }

  void _reportNotInPreset(Rule rule, PluginEntry entry, Uri file) =>
      _errors.report(
        ConfigurationErrorKind.ruleNotInPreset,
        file,
        'assay.rules.${rule.name}.enabled',
        'The adopted preset `${entry.preset.name}` does not contain the rule '
            '`${rule.name}`, so `enabled: true` cannot switch it on. The '
            'preset `${rule.lowestPreset.name}` contains it.',
      );
}
