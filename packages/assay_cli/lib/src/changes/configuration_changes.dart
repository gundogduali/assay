import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/result.dart';

/// The changes between two configurations of one project: what is in
/// effect in [after] and was not in [before], each with its key, the value
/// before and the value after. It is pure: two configurations as the
/// configuration reader gives them in, a list out.
///
/// What is compared is what a project decides in its options files, by the
/// key it is written at:
///
/// - `preset`: the name of the adopted preset, `null` where none is
///   adopted. A development variant of a preset is that preset.
/// - `assay.exclude` and `analyzer.exclude`: the path globs of the paths
///   that nothing judges.
/// - `assay.rules.<rule>.<rule parameter>` for every rule parameter of
///   every rule, the two common ones among them: `enabled`, the switch
///   that turns a single rule off, and `exclude`.
/// - `assay.cross_file.<check>.enabled` and `.exclude` for every cross-file
///   check.
///
/// A value is the one in effect, whichever options file sets it and in
/// whichever form: the default where none does, and for an entry in error
/// the value the entry would have replaced. So a preset that gives a rule
/// parameter another value changes that rule parameter as well. The rules a
/// preset holds are not compared one by one: that a rule is not judged
/// because another preset was adopted is what the change of `preset` says.
///
/// A list is given whole, before and after, and is the same as another
/// when it holds the same entries, in whatever order. A rule that only one
/// of the two configurations knows is not compared.
///
/// The changes are in the order of the keys above, the rules and the
/// cross-file checks each in the order the configuration holds them in.
List<ConfigurationChange> configurationChangesBetween(
  Configuration before,
  Configuration after,
) {
  final was = _settingsOf(before);
  return [
    for (final MapEntry(:key, value: now) in _settingsOf(after).entries)
      if (was.containsKey(key) && !_isSame(was[key], now))
        ConfigurationChange(key: key, before: was[key], after: now),
  ];
}

/// What [configuration] has in effect, each value as JSON holds it, by its
/// key, in the order of the keys.
Map<String, Object?> _settingsOf(Configuration configuration) => {
  'preset': configuration.preset?.name,
  'assay.exclude': configuration.exclude.value,
  'analyzer.exclude': [
    for (final declared in configuration.analyzerExclude) declared.pattern,
  ],
  for (final rule in configuration.rules)
    for (final MapEntry(key: parameter, value: configured)
        in rule.parameterValues.entries)
      'assay.rules.${rule.name}.$parameter': configured.value,
  for (final configured in configuration.crossFileChecks) ...{
    'assay.cross_file.${configured.check.key}.enabled':
        configured.enabled.value,
    'assay.cross_file.${configured.check.key}.exclude':
        configured.exclude.value,
  },
};

/// Whether [one] and [other], two values of one key, are the same: two
/// lists that hold the same entries, or two equal values.
bool _isSame(Object? one, Object? other) {
  if (one is! List<Object?> || other is! List<Object?>) return one == other;
  final entries = {...one};
  final others = {...other};
  return entries.length == others.length && entries.containsAll(others);
}
