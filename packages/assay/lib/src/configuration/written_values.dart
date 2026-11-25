import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/read_errors.dart';
import 'package:assay/src/configuration/yaml_content.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:yaml/yaml.dart';

/// The values that an options file writes under the `assay:` key, as its
/// readers take them: what is of the wrong type is reported to the errors
/// of the read, and is not taken.
extension WrittenValues on ReadErrors {
  /// The value written at [key] of [file] as [kind] takes it, or `null`
  /// when it is of the wrong type, which is an error.
  ConfiguredValue<T>? valueAt<T extends Object>(
    Uri file,
    String key,
    YamlNode raw,
    RuleParameter<T> kind,
  ) {
    final value = kind.parse(plain(raw));
    if (value != null) return ConfiguredValue(value, file);
    wrongType(file, key, kind.valueKind);
    return null;
  }

  /// The map written at [key] of [file], or `null` when nothing is written
  /// there, or when what is written there is not a map, which is an error.
  YamlMap? mapAt(Uri file, String key, YamlNode? node) {
    if (node == null || node.value == null) return null;
    if (node is YamlMap) return node;
    wrongType(file, key, 'a map');
    return null;
  }

  /// The map written for one rule, asset check or cross-file check at
  /// [key] of [file]. Such an entry is a map, or the short form `true` or
  /// `false`, which the caller has already taken; anything else is an
  /// error.
  YamlMap? entryAt(Uri file, String key, YamlNode node) {
    if (node.value == null) return null;
    if (node is YamlMap) return node;
    wrongType(file, key, 'a map, `true` or `false`');
    return null;
  }
}
