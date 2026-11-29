import 'package:assay/assay.dart';
import 'package:assay_cli/src/result/gate_details.dart';
import 'package:path/path.dart' as p;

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
/// - `plugins.assay.diagnostics.<rule>`: whether the rule map of the
///   adopted preset switches a rule on, `true` or `false`, where the preset
///   is the same by its name before and after and its file is not.
/// - `assay.exclude` and `analyzer.exclude`: the path globs of the paths
///   that nothing judges. A path glob of `analyzer.exclude` is read from
///   the directory of the file that declares it, so one that a file in
///   another directory than the root options file declares is given behind
///   the way to that directory, such as `../generated/**`.
/// - `analyzer.errors.<code>`: the severity that the options files give a
///   diagnostic of the standard analysis, as the analyzer takes it:
///   `error`, `warning`, `info` or `ignore`; `null` where they give it
///   none, which is also where a line takes away the one a preset gave.
/// - `analyzer.language.<mode>`: whether a strict language mode of the
///   analyzer is on, `true` or `false`: `strict-casts`, `strict-inference`
///   or `strict-raw-types`. A mode that no file names is off.
/// - `linter.rules.<lint>`: whether an SDK lint is switched on, `true` or
///   `false`, in whichever of the two forms of `linter.rules` it is named.
///   A lint that no file names is off, and so is every lint of a section
///   that a line drops for the analyzer.
/// - `assay.rules.<rule>.<rule parameter>` for every rule parameter of
///   every rule, the two common ones among them: `enabled`, the switch
///   that turns a single rule off, and `exclude`. The switch of a rule that
///   the adopted preset does not hold switches nothing and is not listed.
/// - `assay.cross_file.<check>.<key>` for every key of every cross-file
///   check: `enabled`, `exclude` and the check's own, such as `min_tokens`
///   of `duplicated_code`.
/// - `assay.assets.<check>.<key>` for every key of every asset check:
///   `enabled`, `exclude` and the check's own.
/// - `assay.project_files.<check>.<key>` for every key of every
///   project-file check: `enabled`, `exclude` and the check's own, such as
///   `allowed_hosts` of `cleartext_traffic_allowed`, so that a check of
///   security switched off is a change like any other.
/// - `assay.gate.coverage.<key>` for every key of the gate conditions on
///   coverage: `min_on_new_lines`, `min_overall` and `small_change`, so
///   that a threshold lowered or taken away is a change like any other.
/// - `assay.gate.duplication.<key>` for every key of the gate conditions on
///   duplication: `max_on_new_lines`, `max_overall` and `small_change`, so
///   that a ceiling raised or taken away is a change like any other.
///
/// A value is the one in effect, whichever options file sets it and in
/// whichever form: the default where none does, and for an entry in error
/// the value the entry would have replaced. So a preset that gives a rule
/// parameter, a severity or a strict language mode another value changes
/// that one as well, and a file that is included names an SDK lint like
/// the project's own file does.
///
/// What a preset holds is not compared one by one where another preset
/// was adopted, or one where there was none: that a rule is not judged
/// because of it is what the change of `preset` says, so no entry of a
/// rule map is listed then, and so is that an SDK lint is on under the one
/// preset and off under the other. Such a lint is a change only where a
/// file outside the presets decides it, before or after.
///
/// A list is given whole, before and after, and is the same as another
/// when it holds the same entries, in whatever order; so is a map, which is
/// the same as another when it holds the same value at the same keys. A
/// limit is given as its number, and as no value where there is no limit,
/// and so is a threshold or a ceiling of a gate condition, which is a
/// percent.
/// A rule that only one of the two configurations knows is not compared.
///
/// The changes are in the order of the keys above: the severities, the
/// strict language modes and the SDK lints each in the order of their
/// names, the rules and the checks of each kind each in the order the
/// configuration holds them in.
List<ConfigurationChange> configurationChangesBetween(
  Configuration before,
  Configuration after,
) {
  final was = _settingsOf(before, comparedWith: after);
  final notListed = {
    ..._sdkLintsOnlyThePresetsDecide(before, after),
    ..._switchesWithoutEffect(after),
  };
  return [
    for (final MapEntry(:key, value: now) in _settingsOf(
      after,
      comparedWith: before,
    ).entries)
      if (was.containsKey(key) &&
          !_isSame(was[key], now) &&
          !notListed.contains(key))
        ConfigurationChange(key: key, before: was[key], after: now),
  ];
}

/// The keys of the switches that switch nothing in [after]: those of the
/// rules that the rule map in effect there does not switch on. Whether
/// such a rule judges is the preset's to say, and the entry of the rule in
/// the rule map, or the change of `preset`, says it.
Set<String> _switchesWithoutEffect(Configuration after) => {
  for (final rule in after.rules)
    if (rule.state.value == RuleState.notSwitchedOn)
      'assay.rules.${rule.name}.${RuleParameterSchema.enabled.name}',
};

/// The path glob [declared] of `analyzer.exclude` as it is read from the
/// directory of the root options file at [rootOptions]: as written where
/// its file is in that directory, and behind the way to the directory of
/// its file anywhere else, which is the address of that directory for a
/// file that is at no path beside the root options file.
String _fromTheRoot(AnalyzerExcludePattern declared, Uri rootOptions) {
  final directory = declared.file.resolve('.');
  final root = rootOptions.resolve('.');
  if (directory == root) return declared.pattern;
  if (!directory.isScheme('file') || !root.isScheme('file')) {
    return '$directory${declared.pattern}';
  }
  return p.url.join(
    p.url.relative(directory.path, from: root.path),
    declared.pattern,
  );
}

/// The key of the entry of the rule named [rule] in the rule map of the
/// adopted preset.
String _ruleMapKey(String rule) => 'plugins.assay.diagnostics.$rule';

/// The key of the severity of the diagnostic with [code].
String _severityKey(String code) => 'analyzer.errors.$code';

/// The key of the strict language mode named [mode].
String _languageModeKey(String mode) => 'analyzer.language.$mode';

/// The key of the switch of the SDK lint named [lint].
String _sdkLintKey(String lint) => 'linter.rules.$lint';

/// What [configuration] has in effect, each value as JSON holds it, by its
/// key, in the order of the keys.
///
/// A key that only one of two configurations can have is there where
/// [configuration] or the one it is [comparedWith] gives reason for it.
Map<String, Object?> _settingsOf(
  Configuration configuration, {
  required Configuration comparedWith,
}) => {
  'preset': configuration.preset?.name,
  ..._ruleMapOf(configuration, comparedWith: comparedWith),
  'assay.exclude': configuration.exclude.value,
  'analyzer.exclude': [
    for (final declared in configuration.analyzerExclude)
      _fromTheRoot(declared, configuration.optionsFile),
  ],
  ..._ofTheStandardAnalysis(configuration, comparedWith: comparedWith),
  for (final rule in configuration.rules)
    for (final MapEntry(key: parameter, value: configured)
        in rule.parameterValues.entries)
      'assay.rules.${rule.name}.$parameter': _asJsonHolds(configured.value),
  ..._keysOfChecks('cross_file', [
    for (final configured in configuration.crossFileChecks)
      (configured.check.key, configured.parameterValues),
  ]),
  ..._keysOfChecks('assets', [
    for (final configured in configuration.assetChecks)
      (configured.check.key, configured.parameterValues),
  ]),
  ..._keysOfChecks('project_files', [
    for (final configured in configuration.projectFileChecks)
      (configured.check.key, configured.parameterValues),
  ]),
  for (final MapEntry(key: name, value: set)
      in configuration.gateConditions.directValues.entries)
    'assay.gate.$name': _asJsonHolds(set.value),
  for (final MapEntry(key: name, value: set)
      in configuration.gateConditions.coverageValues.entries)
    'assay.gate.coverage.$name': _asJsonHolds(set.value),
  for (final MapEntry(key: name, value: set)
      in configuration.gateConditions.duplicationValues.entries)
    'assay.gate.duplication.$name': _asJsonHolds(set.value),
};

/// Every key of [checks], the checks of the kind written under
/// `assay.<kind>`, each by its name with its keys in effect: each value as
/// JSON holds it, by `assay.<kind>.<check>.<key>`, in the order of the
/// checks and of their keys.
Map<String, Object?> _keysOfChecks(
  String kind,
  List<(String, Map<String, ConfiguredValue<Object>>)> checks,
) => {
  for (final (check, values) in checks)
    for (final MapEntry(key: parameter, value: set) in values.entries)
      'assay.$kind.$check.$parameter': _asJsonHolds(set.value),
};

/// Whether the rule map of the preset that [configuration] adopts switches
/// each rule on, by the key of the rule in the rule map. None where the
/// configuration it is [comparedWith] adopts another preset by its name,
/// or one of the two adopts none.
Map<String, Object?> _ruleMapOf(
  Configuration configuration, {
  required Configuration comparedWith,
}) => {
  if (configuration.preset?.name == comparedWith.preset?.name)
    for (final rule in configuration.rules)
      _ruleMapKey(rule.name): rule.state.value != RuleState.notSwitchedOn,
};

/// What [configuration] has in effect of what the standard analysis reads
/// for itself: the severities, the strict language modes and the SDK
/// lints. Each has a key where [configuration] or the one it is
/// [comparedWith] names it: a configuration that does not name one has no
/// severity for the code, and has the mode or the lint off.
Map<String, Object?> _ofTheStandardAnalysis(
  Configuration configuration, {
  required Configuration comparedWith,
}) => {
  for (final code in _namedIn(
    configuration.analyzerErrors,
    comparedWith.analyzerErrors,
  ))
    _severityKey(code): configuration.analyzerErrors[code]?.value,
  for (final mode in _namedIn(
    configuration.languageModes,
    comparedWith.languageModes,
  ))
    _languageModeKey(mode): configuration.languageModes[mode]?.value ?? false,
  for (final lint in _namedIn(configuration.sdkLints, comparedWith.sdkLints))
    _sdkLintKey(lint): configuration.sdkLints[lint]?.value ?? false,
};

/// The [value] of a rule parameter as JSON holds it: a limit is its number,
/// and nothing where there is no limit, and so is a threshold and a
/// ceiling; limits by resolution are a map from each resolution, written
/// as `2.0x`, to its number. Every other value is held as it is.
Object? _asJsonHolds(Object value) => switch (value) {
  Limit() => value.toJson(),
  Threshold() => value.toJson(),
  Ceiling() => value.toJson(),
  ResolutionLimits() => value.toJson(),
  _ => value,
};

/// The names that [one] or [other] holds, in their order.
List<String> _namedIn(Map<String, Object> one, Map<String, Object> other) =>
    {...one.keys, ...other.keys}.toList()..sort();

/// The keys of the SDK lints that only the presets decide, where [before]
/// and [after] adopt two different presets, or one of them adopts none:
/// before and after, the lint is named by a file of the adopted preset or
/// by no file. None where the adopted preset is the same.
Set<String> _sdkLintsOnlyThePresetsDecide(
  Configuration before,
  Configuration after,
) {
  if (before.preset?.name == after.preset?.name) return const {};
  bool presetDecides(Configuration configuration, String lint) {
    final file = configuration.sdkLints[lint]?.file;
    return file == null || configuration.presetFiles.contains(file);
  }

  return {
    for (final lint in _namedIn(before.sdkLints, after.sdkLints))
      if (presetDecides(before, lint) && presetDecides(after, lint))
        _sdkLintKey(lint),
  };
}

/// Whether [one] and [other], two values of one key, are the same: two
/// lists that hold the same entries, two maps that hold the same value at
/// the same keys, or two equal values.
bool _isSame(Object? one, Object? other) {
  if (one is Map<Object?, Object?> && other is Map<Object?, Object?>) {
    return one.length == other.length &&
        one.keys.every(
          (key) => other.containsKey(key) && _isSame(one[key], other[key]),
        );
  }
  if (one is! List<Object?> || other is! List<Object?>) return one == other;
  final entries = {...one};
  final others = {...other};
  return entries.length == others.length && entries.containsAll(others);
}
