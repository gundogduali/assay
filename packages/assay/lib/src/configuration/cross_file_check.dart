import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:meta/meta.dart';

/// One of the five cross-file checks.
enum CrossFileCheck {
  /// Reports a declaration nothing in the project refers to.
  unusedCode('unused_code'),

  /// Reports a Dart file no entry point reaches.
  unusedFiles('unused_files'),

  /// Reports a member of a generated localization class that nothing refers
  /// to.
  unusedL10n('unused_l10n'),

  /// Reports a parameter declared nullable to which every call passes a
  /// non-null value.
  unnecessaryNullable('unnecessary_nullable'),

  /// Reports a region of a file that copies of a block of code found
  /// elsewhere in the shipped code of the project cover.
  duplicatedCode('duplicated_code');

  const CrossFileCheck(this.key);

  /// The name of the cross-file check under `assay.cross_file`.
  final String key;

  /// The fewest tokens a block of code has for `duplicated_code` to count
  /// its copies as duplicated.
  static const minTokens = WholeNumberRuleParameter(
    name: 'min_tokens',
    defaultValue: 100,
    minimum: 20,
    description:
        'The fewest tokens a block of code has for its copies to be '
        'duplicated code.',
  );

  /// The fewest lines each copy of a block of code spans for
  /// `duplicated_code` to count it as duplicated.
  static const minLines = WholeNumberRuleParameter(
    name: 'min_lines',
    defaultValue: 10,
    minimum: 1,
    description:
        'The fewest lines each copy of a block of code spans for it to be '
        'duplicated code.',
  );

  /// The keys the check takes under `assay.cross_file.<check>`: `enabled`
  /// and `exclude`, which every cross-file check has, and its own after
  /// them. They are read and compared as the rule parameters of a rule
  /// are.
  RuleParameterSchema get parameterSchema => switch (this) {
    duplicatedCode => const RuleParameterSchema([minTokens, minLines]),
    unusedCode ||
    unusedFiles ||
    unusedL10n ||
    unnecessaryNullable => const RuleParameterSchema(),
  };

  /// The cross-file check whose name is [key], or `null` when none has it.
  static CrossFileCheck? named(String key) {
    for (final check in values) {
      if (check.key == key) return check;
    }
    return null;
  }
}

/// The configuration in effect for one cross-file check.
@immutable
final class CrossFileCheckConfiguration {
  /// Creates the configuration of [check], whose keys in effect are
  /// [parameterValues], each with the file it came from.
  CrossFileCheckConfiguration({
    required this.check,
    required Map<String, ConfiguredValue<Object>> parameterValues,
  }) : parameterValues = Map.unmodifiable(parameterValues),
       parameters = RuleParameters(check.parameterSchema, {
         for (final MapEntry(:key, :value) in parameterValues.entries)
           key: value.value,
       });

  /// Creates the configuration of [check] that no options file sets: each
  /// key of the check at its default.
  CrossFileCheckConfiguration.byDefault(CrossFileCheck check)
    : this(
        check: check,
        parameterValues: {
          for (final parameter in check.parameterSchema.parameters)
            parameter.name: ConfiguredValue(parameter.defaultValue, null),
        },
      );

  /// The cross-file check.
  final CrossFileCheck check;

  /// Every key of the check in effect by its name, `enabled` and `exclude`
  /// first, each with the file it came from.
  final Map<String, ConfiguredValue<Object>> parameterValues;

  /// The values of the keys in effect, as the check takes them.
  final RuleParameters parameters;

  /// Whether the cross-file check is on. It is on unless an options file
  /// switches it off.
  ConfiguredValue<bool> get enabled =>
      _valueOf(RuleParameterSchema.enabled, parameters.enabled);

  /// The path globs where the cross-file check places no result. Of
  /// `duplicated_code`, they are the files it does not read at all, so
  /// that no copy elsewhere is found to be one of theirs.
  ConfiguredValue<List<String>> get exclude =>
      _valueOf(RuleParameterSchema.exclude, parameters.exclude);

  ConfiguredValue<T> _valueOf<T extends Object>(
    RuleParameter<T> parameter,
    T value,
  ) => ConfiguredValue(value, parameterValues[parameter.name]?.file);
}
