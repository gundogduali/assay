import 'package:assay/src/configuration/closest_name.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/configuration_error.dart';
import 'package:assay/src/configuration/cross_file_check.dart';
import 'package:assay/src/configuration/read_errors.dart';
import 'package:assay/src/configuration/yaml_content.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:yaml/yaml.dart';

/// What the files of one read set under `assay.cross_file`: the
/// configuration of each cross-file check.
///
/// Each file is applied key by key over what the files before it set. An
/// entry in error is reported and not applied.
final class CrossFileKey {
  /// Creates the reading of the `assay.cross_file` keys of a project; what
  /// is wrong goes to [_errors].
  CrossFileKey(this._errors);

  final ReadErrors _errors;

  static const BoolRuleParameter _enabled = RuleParameterSchema.enabled;
  static const StringListRuleParameter _excludeList =
      RuleParameterSchema.exclude;

  /// What the files set for the cross-file checks.
  final Map<CrossFileCheck, ConfiguredValue<bool>> _checkEnabled = {};
  final Map<CrossFileCheck, ConfiguredValue<List<String>>> _checkExclude = {};

  /// The configuration of every cross-file check, in the order of the
  /// checks.
  List<CrossFileCheckConfiguration> get checks => List.unmodifiable([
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

  /// Applies [checks], the `assay.cross_file` key of [file], over what the
  /// files before it set.
  void apply(Uri file, YamlNode checks) {
    final section = _mapAt(file, 'assay.cross_file', checks);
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
        _applyEntry(file, check, entry, raw);
      }
    }
  }

  void _applyEntry(Uri file, CrossFileCheck check, String entry, YamlNode raw) {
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
  YamlMap? _mapAt(Uri file, String key, YamlNode node) {
    if (node.value == null) return null;
    if (node is YamlMap) return node;
    _errors.wrongType(file, key, 'a map');
    return null;
  }

  /// The map written for one cross-file check at [key] of [file]. Such an
  /// entry is a map, or the short form `true` or `false`, which the caller
  /// has already taken; anything else is an error.
  YamlMap? _entryAt(Uri file, String key, YamlNode node) {
    if (node.value == null) return null;
    if (node is YamlMap) return node;
    _errors.wrongType(file, key, 'a map, `true` or `false`');
    return null;
  }
}
