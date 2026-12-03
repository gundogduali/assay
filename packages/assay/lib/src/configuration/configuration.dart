import 'package:assay/src/configuration/asset_check.dart';
import 'package:assay/src/configuration/configuration_error.dart';
import 'package:assay/src/configuration/cross_file_check.dart';
import 'package:assay/src/configuration/gate_conditions.dart';
import 'package:assay/src/configuration/generated_code.dart';
import 'package:assay/src/configuration/project_file_check.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/tier.dart';
import 'package:meta/meta.dart';

/// The path globs `assay.exclude` has when no options file sets it: the
/// common generated files, and generated localization output.
///
/// The last two are the generated localization output: the file names
/// Flutter's localization generator writes by default, in any directory.
///
/// A generated file of another name is excluded by its header, whatever
/// `assay.exclude` holds: a Dart file that declares itself generated code
/// in its leading comment (see [declaresGeneratedCode]).
const List<String> defaultExcludePatterns = [
  '**/*.g.dart',
  '**/*.freezed.dart',
  '**/*.gen.dart',
  '**/*.mocks.dart',
  '**/app_localizations.dart',
  '**/app_localizations_*.dart',
];

/// The strict language modes of the analyzer, by the keys they have under
/// `analyzer.language`: each makes the standard analysis report what it
/// otherwise lets pass, and the strict preset switches on all three.
const List<String> strictLanguageModes = [
  'strict-casts',
  'strict-inference',
  'strict-raw-types',
];

/// One of assay's three presets. Each contains the one before it.
enum Preset {
  /// The blocking rules only, but those that wait in a later preset.
  core,

  /// Every rule but those that wait in `strict`, with moderate limits.
  recommended,

  /// Every rule, with tight limits.
  strict;

  /// The name of the package that ships the presets. It holds the preset
  /// files only and depends on no package, so that a project can depend on
  /// it whatever else it depends on. It is not the `assay` package of the
  /// rules and the plugin, which a project does not depend on.
  static const package = 'assay_lints';

  /// The address of the preset file the package ships: what a project
  /// writes after `include:` to adopt the preset.
  Uri get address => Uri.parse('package:$package/$name.yaml');

  /// The first preset that contains a rule of [tier], unless the rule says
  /// otherwise by its own lowest preset.
  static Preset firstContaining(Tier tier) => switch (tier) {
    Tier.blocking => core,
    Tier.advisory => recommended,
  };
}

/// The preset a project adopted, and the file it arrived from.
@immutable
final class AdoptedPreset {
  /// Creates the record of an adopted preset.
  const AdoptedPreset({
    required this.preset,
    required this.file,
    required this.isDevelopmentVariant,
  });

  /// Which of the three presets it is.
  final Preset preset;

  /// The address of the preset file whose `plugins.assay` entry is in
  /// effect.
  final Uri file;

  /// Whether the file is the development variant of the preset: a file of
  /// the preset's name that is not the one the `assay_lints` package ships, and
  /// whose content is identical to that one's apart from the source of the
  /// plugin.
  final bool isDevelopmentVariant;

  /// The name of the preset, as a project writes it.
  String get name => preset.name;
}

/// One value of the configuration in effect, with the options file it came
/// from.
@immutable
final class ConfiguredValue<T extends Object> {
  /// Creates a value that the options file at [file] sets, or a default
  /// when [file] is `null`; a value laid over its default part by part
  /// has the file of each part that a file sets in [fileOfPart].
  const ConfiguredValue(this.value, this.file, {this.fileOfPart = const {}});

  /// The value in effect.
  final T value;

  /// The address of the options file that sets the value, or `null` when no
  /// options file sets it and it is the default. Of a value laid over its
  /// default part by part, it is the last file that sets a part of it.
  final Uri? file;

  /// Of a value laid over its default part by part, such as the limits of
  /// an image by resolution, the address of the options file that sets
  /// each part, by the name of the part. A part that is not here is at its
  /// default.
  final Map<String, Uri> fileOfPart;

  /// Whether no options file sets the value.
  bool get isDefault => file == null;
}

/// Whether a rule judges the project.
enum RuleState {
  /// The rule map switches the rule on and nothing switches it off.
  on,

  /// The rule map switches the rule on, and `enabled: false` under the
  /// `assay:` key switches it off.
  switchedOff,

  /// The rule map in effect does not switch the rule on: the adopted preset
  /// does not contain it, or no preset is adopted.
  notSwitchedOn,
}

/// The configuration in effect for one rule.
@immutable
final class RuleConfiguration {
  /// Creates the configuration of the rule named [name].
  const RuleConfiguration({
    required this.name,
    required this.state,
    required this.parameters,
    required this.parameterValues,
  });

  /// The name of the rule.
  final String name;

  /// Whether the rule judges the project, with the file that decides it: the
  /// file of the rule map, or the file that switches the rule off.
  final ConfiguredValue<RuleState> state;

  /// The rule parameters in effect, as the rule takes them.
  final RuleParameters parameters;

  /// Every rule parameter in effect by its name, the two common ones first,
  /// each with the file it came from.
  final Map<String, ConfiguredValue<Object>> parameterValues;

  /// Whether the rule is on.
  bool get isOn => state.value == RuleState.on;
}

/// One path glob of `analyzer.exclude`, which assay honours as well.
@immutable
final class AnalyzerExcludePattern {
  /// Creates the pattern [pattern] written in the options file at [file].
  const AnalyzerExcludePattern({required this.pattern, required this.file});

  /// The path glob as written.
  final String pattern;

  /// The address of the options file that declares the pattern. The analyzer
  /// reads the pattern relative to the directory of that file.
  final Uri file;
}

/// The configuration assay uses for one project, as its options file and the
/// files that file includes produce it.
///
/// It is always usable. Where an entry is in error, [errors] names it and
/// the value in effect is the one the entry would have replaced: the
/// preset's, or the default. No rule is switched off because of an error.
@immutable
final class Configuration {
  /// Creates a configuration.
  const Configuration({
    required this.optionsFile,
    required this.preset,
    required this.ruleMapFile,
    required this.exclude,
    required this.analyzerExclude,
    required this.rules,
    required this.crossFileChecks,
    required this.assetChecks,
    required this.projectFileChecks,
    required this.errors,
    this.gateConditions = const GateConditionsConfiguration(),
    this.sdkLints = const {},
    this.analyzerErrors = const {},
    this.languageModes = const {},
    this.presetFiles = const {},
  });

  /// The address of the project's root options file.
  final Uri optionsFile;

  /// The adopted preset, or `null` when no preset is adopted.
  final AdoptedPreset? preset;

  /// The address of the preset file whose `plugins.assay` entry is in
  /// effect: its rule map says which rules are on. `null` when no preset is
  /// adopted. No other file's entry is ever in effect.
  final Uri? ruleMapFile;

  /// The path globs of `assay.exclude`: the paths no rule and no metric
  /// judges, and where no cross-file result is placed. Neither is judged a
  /// Dart file that declares itself generated code, whatever they are (see
  /// [declaresGeneratedCode]).
  final ConfiguredValue<List<String>> exclude;

  /// The path globs of `analyzer.exclude`, from every file of the `include:`
  /// chain, as far as no file above them drops the list for the analyzer
  /// by writing something else in its place.
  final List<AnalyzerExcludePattern> analyzerExclude;

  /// The configuration of every known rule, in the order of the known rules.
  final List<RuleConfiguration> rules;

  /// The configuration of the five cross-file checks, in the order of the
  /// checks.
  final List<CrossFileCheckConfiguration> crossFileChecks;

  /// The configuration of the three asset checks, in the order of the
  /// checks.
  final List<AssetCheckConfiguration> assetChecks;

  /// The configuration of the five project-file checks, in the order of
  /// the checks.
  final List<ProjectFileCheckConfiguration> projectFileChecks;

  /// The gate conditions under `assay.gate`: none unless an options file
  /// writes one.
  final GateConditionsConfiguration gateConditions;

  /// Every configuration error, in the order the files were read.
  final List<ConfigurationError> errors;

  /// The SDK lints that the options files name under `linter.rules`, each
  /// by its name in lower case: whether it is switched on, and the file
  /// that says so. A lint is named by a list, which switches each of its
  /// names on, or by a map, which switches a name on or off. The files are
  /// merged as the analyzer merges them, a file over the files it includes,
  /// and the lints are those of the merged whole: a `linter.rules` that is
  /// written as a word or a number drops every lint of the files below it,
  /// and a lint whose value the analyzer does not take is off. A lint that
  /// no file names is not here, and is off.
  ///
  /// assay judges with none of it: the standard analysis reads the lints
  /// itself. It is here so that two configurations can be compared.
  final Map<String, ConfiguredValue<bool>> sdkLints;

  /// The severities that the options files give under `analyzer.errors`,
  /// each by the code of its diagnostic in lower case: the severity as the
  /// analyzer takes it, `error`, `warning`, `info` or `ignore`, and the
  /// file that gives it. The files are merged as the analyzer merges them,
  /// a file over the files it includes, and the severities are those of
  /// the merged whole: an `analyzer.errors` that is written and is no map
  /// drops every severity of the files below it, and a value that is no
  /// severity leaves its code with none. Whether the analyzer knows the
  /// code is the analyzer's to say.
  ///
  /// assay judges with none of it: the standard analysis reads the
  /// severities itself. It is here so that two configurations can be
  /// compared.
  final Map<String, ConfiguredValue<String>> analyzerErrors;

  /// The [strictLanguageModes] that the options files name under
  /// `analyzer.language`, each by its key: whether it is on, and the file
  /// that says so. The files are merged as the analyzer merges them, a
  /// file over the files it includes: a mode is on with `true`, and off
  /// with `false` or any other value written for it. A mode that no file
  /// names is not here, and is off.
  ///
  /// assay judges with none of it: the standard analysis reads the modes
  /// itself. It is here so that two configurations can be compared.
  final Map<String, ConfiguredValue<bool>> languageModes;

  /// The addresses of the files the adopted preset is made of: its own
  /// file, and every file that file includes, directly or through another.
  /// Empty when no preset is adopted.
  final Set<Uri> presetFiles;

  /// Whether the configuration is in error.
  bool get hasErrors => errors.isNotEmpty;

  /// The rules that are on.
  Iterable<RuleConfiguration> get rulesOn => rules.where((rule) => rule.isOn);

  /// The rules that `enabled: false` switches off.
  Iterable<RuleConfiguration> get rulesOff =>
      rules.where((rule) => rule.state.value == RuleState.switchedOff);

  /// The configuration of the rule named [name], or `null` when no known
  /// rule has that name.
  RuleConfiguration? rule(String name) {
    for (final rule in rules) {
      if (rule.name == name) return rule;
    }
    return null;
  }

  /// The configuration of [check]. A configuration that a reader gives
  /// holds one of each check; for one made without [check], this throws a
  /// [StateError].
  CrossFileCheckConfiguration crossFileCheck(CrossFileCheck check) =>
      crossFileChecks.firstWhere(
        (configured) => configured.check == check,
        orElse: () => throw _unconfigured(check),
      );

  /// The configuration of [check], as for [crossFileCheck].
  AssetCheckConfiguration assetCheck(AssetCheck check) =>
      assetChecks.firstWhere(
        (configured) => configured.check == check,
        orElse: () => throw _unconfigured(check),
      );

  /// The configuration of [check], as for [crossFileCheck].
  ProjectFileCheckConfiguration projectFileCheck(ProjectFileCheck check) =>
      projectFileChecks.firstWhere(
        (configured) => configured.check == check,
        orElse: () => throw _unconfigured(check),
      );

  /// The error of a lookup of [check], which the configuration lacks.
  static StateError _unconfigured(Enum check) =>
      StateError('The configuration holds no configuration of ${check.name}.');
}
