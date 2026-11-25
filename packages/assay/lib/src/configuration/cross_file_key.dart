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

  /// What the files set for the cross-file checks, by check and then by
  /// the name of the key. An entry in error is never among them. A value
  /// written takes the place of the one before it as a whole: no key of a
  /// cross-file check is laid over the one before it part by part.
  final Map<CrossFileCheck, Map<String, ConfiguredValue<Object>>> _values = {};

  /// The configuration of every cross-file check, in the order of the
  /// checks: each key of a check as a file sets it, or its default.
  List<CrossFileCheckConfiguration> get checks => List.unmodifiable([
    for (final check in CrossFileCheck.values)
      CrossFileCheckConfiguration(
        check: check,
        parameterValues: {
          for (final parameter in check.parameterSchema.parameters)
            parameter.name:
                _values[check]?[parameter.name] ??
                ConfiguredValue(parameter.defaultValue, null),
        },
      ),
  ]);

  /// Applies [checks], the `assay.cross_file` key of [file], over what the
  /// files before it set.
  void apply(Uri file, YamlNode checks) {
    final section = _mapAt(file, 'assay.cross_file', checks);
    if (section == null) return;
    for (final (name, value) in entriesOf(section)) {
      final key = 'assay.cross_file.$name';
      final check = CrossFileCheck.named(name);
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
        (_values[check] ??= {})[RuleParameterSchema.enabled.name] =
            ConfiguredValue(enabled, file);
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
    final parameter = check.parameterSchema.find(entry);
    if (parameter == null) {
      _errors.report(
        ConfigurationErrorKind.unknownKey,
        file,
        key,
        _noKeyNamed(entry, check),
      );
      return;
    }
    final value = _valueAt(file, key, raw, parameter);
    if (value != null) (_values[check] ??= {})[parameter.name] = value;
  }

  /// What is said of [entry], which none of the keys of [check] is: with
  /// the keys of the check. A check that has only the keys every check has
  /// is not named, since its keys are those of any check.
  static String _noKeyNamed(String entry, CrossFileCheck check) {
    final schema = check.parameterSchema;
    final [...others, last] = [
      for (final known in schema.parameters) '`${known.name}`',
    ];
    final head = schema.own.isEmpty
        ? 'A cross-file check'
        : 'The cross-file check `${check.key}`';
    return '$head has no key `$entry`. Its keys are ${others.join(', ')} '
        'and $last.';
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
