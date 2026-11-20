import 'package:meta/meta.dart';

/// What is wrong with an entry of the configuration.
enum ConfigurationErrorKind {
  /// An options file is not YAML, or is not a map.
  invalidOptionsFile,

  /// An `include:` names a file that cannot be read, or one that includes
  /// itself.
  invalidInclude,

  /// No preset is adopted and no file has a `plugins.assay` entry.
  noPreset,

  /// The project's own options file, or a file it includes that is not a
  /// preset, has a `plugins.assay` entry that replaces a preset's.
  pluginEntryReplacesPreset,

  /// A key that the `assay:` key does not have.
  unknownKey,

  /// A name that no known rule has.
  unknownRule,

  /// A name that none of the four cross-file checks has.
  unknownCrossFileCheck,

  /// A name that no rule parameter of the rule has.
  unknownRuleParameter,

  /// A value of the wrong type.
  wrongType,

  /// `enabled: true` for a rule that the rule map in effect does not switch
  /// on.
  ruleNotInPreset,
}

/// One entry of the configuration that is in error, with the options file
/// and the key it is written at.
@immutable
final class ConfigurationError {
  /// Creates a configuration error.
  const ConfigurationError({
    required this.kind,
    required this.file,
    required this.key,
    required this.message,
  });

  /// What is wrong.
  final ConfigurationErrorKind kind;

  /// The address of the options file the entry is written in.
  final Uri file;

  /// The key of the entry, its parts joined by dots, such as
  /// `assay.rules.avoid_dynamic.enabled`. `null` when the file as a whole is
  /// in error.
  final String? key;

  /// What is wrong and what to do about it, in one line.
  final String message;

  @override
  String toString() =>
      key == null ? '$file: $message' : '$file: $key: $message';
}
