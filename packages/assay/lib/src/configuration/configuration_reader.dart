import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/configuration_error.dart';
import 'package:assay/src/configuration/preset_content.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_registry.dart';
import 'package:yaml/yaml.dart';

/// Reads the configuration of one project from the text of its root options
/// file.
///
/// [optionsFile] is the address of the root options file and [text] its
/// content. [readIncluded] gives the text of a file that an `include:`
/// names, or `null` when there is no such file. It is asked with the address
/// the `include:` resolves to: a `package:` address as written, any other
/// address relative to the file that includes it. [rules] holds the known
/// rules, whose names, tiers and rule parameter schemas the configuration is
/// checked against.
///
/// The reader touches no file system and reads no options file other than
/// the root one, the files its `include:` chain reaches, and the preset that
/// a file of a preset's name is compared with. It asks [readIncluded] for
/// that preset by the address `package:assay_lints/<preset>.yaml`, which is
/// how both hosts hand it the preset file the `assay_lints` package of the
/// project ships.
Configuration readConfiguration({
  required Uri optionsFile,
  required String text,
  required String? Function(Uri address) readIncluded,
  required RuleRegistry rules,
}) {
  final reading = _Reading(optionsFile, readIncluded, rules)..readRoot(text);
  return reading.configuration();
}

/// The `plugins.assay` entry of a preset file. No other file's entry is ever
/// in effect.
final class _PluginEntry {
  _PluginEntry(this.preset, this.ruleMap);

  /// The preset the entry is the entry of, with the file it is written in.
  final AdoptedPreset preset;

  /// Its rule map: every name it lists, with whether it switches the name
  /// on.
  final Map<String, bool> ruleMap;

  Uri get file => preset.file;

  /// Whether the rule map switches on the rule named [name].
  bool switchesOn(String name) => ruleMap[name] ?? false;
}

/// What an options file is to the reader: a preset file, or any other file.
final class _FileKind {
  const _FileKind.preset(AdoptedPreset this.preset) : namedLike = null;

  const _FileKind.other({this.namedLike}) : preset = null;

  /// The preset the file is: the one the `assay_lints` package ships, or a
  /// development variant of it. `null` for any other file.
  final AdoptedPreset? preset;

  /// The preset whose name a file that is not a preset has, when it has
  /// one: its content differs from that preset's in more than the source of
  /// the plugin.
  final Preset? namedLike;
}

/// A `plugins.assay` entry written in a file that is not a preset.
typedef _EntryOutsidePreset = ({
  Uri file,
  Preset? namedLike,
  bool namesPluginSource,
});

/// The state of one read: what the files applied so far produce.
///
/// Files are applied as the analyzer applies them: the files a file includes
/// first, in the order written, then the file itself over them.
final class _Reading {
  _Reading(this._root, this._readIncluded, this._rules);

  /// The address of the project's root options file.
  final Uri _root;
  final String? Function(Uri address) _readIncluded;
  final RuleRegistry _rules;

  final List<ConfigurationError> _errors = [];

  /// Whether a file of the `include:` chain could not be read, so that what
  /// it sets is unknown.
  bool _chainIsIncomplete = false;

  /// The `plugins.assay` entry in effect: the one of a preset file.
  _PluginEntry? _entry;

  /// The `plugins.assay` entries of the files that are not presets, as far
  /// as no preset's entry replaced them: a preset that is included after
  /// such a file replaces its entry whole, as the analyzer reads it.
  final List<_EntryOutsidePreset> _entriesOutsidePreset = [];

  /// The rule parameters that the files set, by rule name and then by the
  /// name of the rule parameter. An entry in error is never among them.
  final Map<String, Map<String, ConfiguredValue<Object>>> _ruleValues = {};

  ConfiguredValue<List<String>> _exclude = const ConfiguredValue(
    defaultExcludePatterns,
    null,
  );

  final List<AnalyzerExcludePattern> _analyzerExclude = [];

  /// The severities the files give under `analyzer.errors`, by the code of
  /// the diagnostic in lower case.
  final Map<String, ConfiguredValue<String>> _analyzerErrors = {};

  /// The SDK lints the files name under `linter.rules`, by the name of the
  /// lint in lower case, each with whether it is switched on.
  final Map<String, ConfiguredValue<bool>> _sdkLints = {};

  /// The files that each file of the `include:` chain includes itself.
  final Map<Uri, Set<Uri>> _included = {};

  /// What the files set for the cross-file checks.
  final Map<CrossFileCheck, ConfiguredValue<bool>> _checkEnabled = {};
  final Map<CrossFileCheck, ConfiguredValue<List<String>>> _checkExclude = {};

  void readRoot(String text) {
    final options = _optionsOf(_root, text);
    if (options == null) return;
    _applyIncludes(_root, options, {_root});
    _applyAnalyzerExclude(_root, options.nodes['analyzer']);
    _applyAnalyzerErrors(_root, options.nodes['analyzer']);
    _applySdkLints(_root, options.nodes['linter']);
    _applyPluginsOf(_root, options);
    _applyAssay(_root, options.nodes['assay']);
  }

  Configuration configuration() {
    _checkRuleMap();
    final rules = List<RuleConfiguration>.unmodifiable(
      _rules.rules.map(_ruleConfiguration),
    );
    return Configuration(
      optionsFile: _root,
      preset: _entry?.preset,
      ruleMapFile: _entry?.file,
      exclude: _exclude,
      analyzerExclude: List.unmodifiable(_analyzerExclude),
      rules: rules,
      crossFileChecks: List.unmodifiable([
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
      ]),
      errors: List.unmodifiable(_errors),
      sdkLints: Map.unmodifiable(_sdkLints),
      analyzerErrors: Map.unmodifiable(_analyzerErrors),
      presetFiles: Set.unmodifiable(_filesOf(_entry?.file)),
    );
  }

  /// [file] and every file it includes, directly or through another. None
  /// when [file] is `null`.
  Set<Uri> _filesOf(Uri? file) {
    final files = <Uri>{};
    void add(Uri one) {
      if (files.add(one)) _included[one]?.forEach(add);
    }

    if (file != null) add(file);
    return files;
  }

  /// Reports an error, once: a file that the chain reaches by two ways is
  /// applied twice, as the analyzer applies it.
  void _error(
    ConfigurationErrorKind kind,
    Uri file,
    String? key,
    String message,
  ) {
    final isKnown = _errors.any(
      (error) => error.kind == kind && error.file == file && error.key == key,
    );
    if (isKnown) return;
    _errors.add(
      ConfigurationError(kind: kind, file: file, key: key, message: message),
    );
  }

  /// The content of the options file [file], whose text is [text]. `null`
  /// when the text is not an options file, which is an error.
  YamlMap? _optionsOf(Uri file, String text) {
    final YamlNode options;
    try {
      options = loadYamlNode(text, sourceUrl: file);
    } on YamlException catch (exception) {
      _unreadable(file, 'The file is not YAML: ${exception.message}');
      return null;
    }
    if (options is YamlMap) return options;
    if (options.value == null) return YamlMap();
    _unreadable(file, 'The file is not a map of options.');
    return null;
  }

  void _unreadable(Uri file, String message) {
    _chainIsIncomplete = true;
    _error(ConfigurationErrorKind.invalidOptionsFile, file, null, message);
  }

  void _invalidInclude(Uri file, String message) {
    _chainIsIncomplete = true;
    _error(ConfigurationErrorKind.invalidInclude, file, 'include', message);
  }

  /// Applies every file that [options], the content of [file], includes.
  /// [chain] holds the files that led to [file], itself included.
  void _applyIncludes(Uri file, YamlMap options, Set<Uri> chain) {
    for (final written in _includesOf(options.nodes['include'])) {
      final address = _addressOf(file, written);
      if (address == null) {
        _invalidInclude(file, '`$written` is not the address of a file.');
        continue;
      }
      if (chain.contains(address)) {
        _invalidInclude(file, 'The file `$address` includes itself.');
        continue;
      }
      final text = _readIncluded(address);
      if (text == null) {
        _invalidInclude(file, 'The file `$address` cannot be read.');
        continue;
      }
      final included = _optionsOf(address, text);
      if (included == null) continue;
      (_included[file] ??= {}).add(address);
      _applyIncludes(address, included, {...chain, address});
      _applyAnalyzerExclude(address, included.nodes['analyzer']);
      _applyAnalyzerErrors(address, included.nodes['analyzer']);
      _applySdkLints(address, included.nodes['linter']);
      _applyPluginsOf(address, included);
      _applyAssay(address, included.nodes['assay']);
    }
  }

  /// The address that [written], an `include:` of [file], resolves to, or
  /// `null` when it is no address.
  Uri? _addressOf(Uri file, String written) {
    final reference = Uri.tryParse(written);
    return reference == null ? null : file.resolveUri(reference);
  }

  /// The addresses an `include:` names: one string, or a list of strings.
  List<String> _includesOf(YamlNode? include) => switch (include) {
    YamlScalar(value: final String address) => [address],
    YamlList(:final nodes) => [
      for (final node in nodes)
        if (node case YamlScalar(value: final String address)) address,
    ],
    _ => const [],
  };

  /// Adds the path globs of `analyzer.exclude` in [file] to those of the
  /// files before it, as the analyzer does. What is not a string there is
  /// the analyzer's to report.
  void _applyAnalyzerExclude(Uri file, YamlNode? analyzer) {
    if (analyzer is! YamlMap) return;
    final exclude = analyzer.nodes['exclude'];
    if (exclude is! YamlList) return;
    for (final node in exclude.nodes) {
      if (node case YamlScalar(value: final String pattern)) {
        final isKnown = _analyzerExclude.any(
          (known) => known.pattern == pattern && known.file == file,
        );
        if (isKnown) continue;
        _analyzerExclude.add(
          AnalyzerExcludePattern(pattern: pattern, file: file),
        );
      }
    }
  }

  /// Applies the severities of `analyzer.errors` in [file] code by code
  /// over those of the files before it, as the analyzer does. A severity is
  /// kept as written, in lower case, whatever scalar it is: the analyzer
  /// reads `false` as `ignore`. What is no scalar there is the analyzer's
  /// to report.
  void _applyAnalyzerErrors(Uri file, YamlNode? analyzer) {
    if (analyzer is! YamlMap) return;
    final errors = analyzer.nodes['errors'];
    if (errors is! YamlMap) return;
    for (final (code, severity) in _entriesOf(errors)) {
      if (severity is! YamlScalar || severity.value == null) continue;
      _analyzerErrors[code.toLowerCase()] = ConfiguredValue(
        '${severity.value}'.toLowerCase(),
        file,
      );
    }
  }

  /// Applies the SDK lints of `linter.rules` in [file] name by name over
  /// those of the files before it, as the analyzer does: a list switches
  /// every name on, and a map switches a name on or off. A `linter`
  /// section that is no map drops what the files before it say, as it does
  /// for the analyzer.
  void _applySdkLints(Uri file, YamlNode? linter) {
    if (linter == null || linter.value == null) return;
    if (linter is! YamlMap) {
      _sdkLints.clear();
      return;
    }
    for (final MapEntry(key: name, value: isOn) in _ruleMapOf(
      linter.nodes['rules'],
    ).entries) {
      _sdkLints[name.toLowerCase()] = ConfiguredValue(isOn, file);
    }
  }

  /// Applies the `plugins` section of [options], the content of [file]: the
  /// project's own file or a file it includes.
  ///
  /// Only a preset carries a `plugins.assay` entry. The entry of a preset
  /// file is applied as the analyzer applies it: it replaces the one in
  /// effect whole. An entry in any other file is an error, and the entry in
  /// effect stays: at once where a preset's entry is in effect, which it
  /// would replace, and once every file is applied where none is (see
  /// [_checkRuleMap]). So it is where a section that is not a map would
  /// clear the entry of a preset.
  void _applyPluginsOf(Uri file, YamlMap options) {
    final plugins = options.nodes['plugins'];
    if (plugins == null) return;
    final entry = plugins is YamlMap ? plugins.nodes['assay'] : null;
    // A section that holds the entries of other plugins only changes nothing.
    if (plugins is YamlMap && entry == null) return;
    final kind = _kindOf(file, options);
    if (kind == null) return;
    final preset = kind.preset;
    if (preset != null) {
      _applyPresetPlugins(preset, plugins);
      return;
    }
    final adopted = _entry?.preset;
    if (entry == null) {
      // The section is not a map, which clears the entry in effect.
      if (adopted != null) _reportReplaces(file, kind, 'plugins', adopted);
      return;
    }
    final outside = (
      file: file,
      namedLike: kind.namedLike,
      namesPluginSource: _namesPluginSource(entry),
    );
    if (adopted == null) {
      _entriesOutsidePreset.add(outside);
    } else if (outside.namesPluginSource) {
      _reportReplaces(file, kind, 'plugins.assay', adopted);
    } else {
      _reportOutsidePreset(
        outside,
        'the rule map of the adopted preset `${adopted.name}` stays as it is',
        'Remove it, and $_tuneUnderAssay',
      );
    }
  }

  /// Applies the `plugins` section of the preset file [preset] as the
  /// analyzer does: its `plugins.assay` entry replaces the one in effect
  /// whole, and a section that is not a map clears it.
  void _applyPresetPlugins(AdoptedPreset preset, YamlNode plugins) {
    if (plugins is! YamlMap) {
      _entry = null;
      return;
    }
    final entry = plugins.nodes['assay'];
    if (entry == null || !_namesPluginSource(entry)) return;
    _entry = _PluginEntry(
      preset,
      entry is YamlMap ? _ruleMapOf(entry.nodes['diagnostics']) : const {},
    );
    _entriesOutsidePreset.clear();
  }

  /// What [file], whose content is [options], is to the reader, or `null`
  /// when that cannot be told, which is an error.
  ///
  /// A preset is the file at `package:assay_lints/<preset>.yaml`, which the
  /// `assay_lints` package ships. A development variant of a preset is a
  /// file of the preset's name anywhere else whose content is identical to
  /// that preset's apart from the source of the plugin. A file of a preset's name
  /// whose content differs is not a preset, and neither is the project's own
  /// file.
  _FileKind? _kindOf(Uri file, YamlMap options) {
    if (file == _root || file.pathSegments.isEmpty) {
      return const _FileKind.other();
    }
    for (final preset in Preset.values) {
      if (file.pathSegments.last != '${preset.name}.yaml') continue;
      final shipped = preset.address;
      if (file == shipped) {
        return _FileKind.preset(
          AdoptedPreset(
            preset: preset,
            file: file,
            isDevelopmentVariant: false,
          ),
        );
      }
      final shippedContent = _contentOf(shipped);
      if (shippedContent == null) {
        _chainIsIncomplete = true;
        _error(
          ConfigurationErrorKind.presetNotComparable,
          file,
          'plugins.assay',
          'This file is named like the preset `${preset.name}`, and whether '
              'it is the development variant of that preset cannot be told: '
              'the preset `$shipped` cannot be read to compare it with. Add '
              '`${Preset.package}` to the `dev_dependencies` of the project '
              'and fetch its packages.',
        );
        return null;
      }
      final isVariant = sameContent(
        withoutPluginSource(_plain(options)),
        withoutPluginSource(shippedContent),
      );
      return isVariant
          ? _FileKind.preset(
              AdoptedPreset(
                preset: preset,
                file: file,
                isDevelopmentVariant: true,
              ),
            )
          : _FileKind.other(namedLike: preset);
    }
    return const _FileKind.other();
  }

  /// The content of the options file at [address] as plain maps, lists and
  /// scalars, or `null` when the file cannot be read or is no options file.
  Map<String, Object?>? _contentOf(Uri address) {
    final text = _readIncluded(address);
    if (text == null) return null;
    try {
      final options = loadYamlNode(text, sourceUrl: address);
      return options is YamlMap
          ? {for (final (key, value) in _entriesOf(options)) key: _plain(value)}
          : null;
    } on YamlException {
      return null;
    }
  }

  /// Reports that [file], which is of [kind] and no preset, replaces or
  /// clears at [key] the entry of the adopted preset [adopted].
  void _reportReplaces(
    Uri file,
    _FileKind kind,
    String key,
    AdoptedPreset adopted,
  ) => _error(
    ConfigurationErrorKind.pluginEntryOutsidePreset,
    file,
    key,
    '${_notAPreset(file, kind.namedLike)} and replaces the entry of the '
    'adopted preset `${adopted.name}`, which drops its rule map. Remove it, '
    'and $_tuneUnderAssay',
  );

  /// Reports the `plugins.assay` entry [outside], which no preset's entry
  /// replaces. [whatStays] says what the entry leaves as it is where the
  /// analyzer ignores it, and [whatToDo] what to do about the entry.
  void _reportOutsidePreset(
    _EntryOutsidePreset outside,
    String whatStays,
    String whatToDo,
  ) => _error(
    ConfigurationErrorKind.pluginEntryOutsidePreset,
    outside.file,
    'plugins.assay',
    outside.namesPluginSource
        ? '${_notAPreset(outside.file, outside.namedLike)}, and only a '
              'preset carries a `plugins.assay` entry. $whatToDo'
        : 'This `plugins.assay` entry names no plugin source, so the '
              'analyzer ignores it: it has no effect, and $whatStays. It is '
              'not allowed all the same: only a preset carries a '
              '`plugins.assay` entry. $whatToDo',
  );

  /// The start of a message about [file], which is not a preset and may be
  /// named like the preset [namedLike].
  String _notAPreset(Uri file, Preset? namedLike) {
    if (file == _root) return "The project's own file is not a preset";
    if (namedLike == null) return 'This file is not a preset';
    return 'This file is named like the preset `${namedLike.name}` but '
        'differs from `${namedLike.address}` in more than the source of '
        'the plugin, so it is not a preset';
  }

  /// Reports what only shows once every file is applied: a `plugins.assay`
  /// entry outside a preset that no preset's entry replaced, that no preset
  /// is adopted, or that the rule map in effect names an unknown rule.
  void _checkRuleMap() {
    for (final outside in _entriesOutsidePreset) {
      _reportOutsidePreset(
        outside,
        'no rule map is in effect',
        'Remove it, adopt a preset with `include: ${Preset.core.address}`, '
            'and $_tuneUnderAssay',
      );
    }
    final entry = _entry;
    if (entry == null) {
      if (_chainIsIncomplete || _entriesOutsidePreset.isNotEmpty) return;
      _error(
        ConfigurationErrorKind.noPreset,
        _root,
        'include',
        'No preset is adopted, so assay judges nothing. Run `assay init` to '
            'adopt a preset.',
      );
      return;
    }
    for (final name in entry.ruleMap.keys) {
      if (_rules.find(name) != null) continue;
      _error(
        ConfigurationErrorKind.unknownRule,
        entry.file,
        'plugins.assay.diagnostics.$name',
        _noRuleNamed(name),
      );
    }
  }

  /// Whether [entry] says where the plugin comes from. The analyzer takes
  /// nothing else as a plugin's entry.
  bool _namesPluginSource(YamlNode entry) {
    if (entry case YamlScalar(value: String())) return true;
    if (entry is! YamlMap) return false;
    bool isString(String key) =>
        entry.nodes[key] is YamlScalar && entry.nodes[key]?.value is String;
    final git = entry.nodes['git'];
    return isString('version') ||
        isString('path') ||
        isString('git') ||
        (git is YamlMap && git.nodes['url']?.value is String);
  }

  /// The rule map [ruleMap] as the analyzer reads it: a list switches every
  /// name on, and a map switches a name on with `true` or a severity.
  Map<String, bool> _ruleMapOf(YamlNode? ruleMap) => switch (ruleMap) {
    YamlList(:final nodes) => {
      for (final node in nodes)
        if (node case YamlScalar(value: final String name)) name: true,
    },
    YamlMap(:final nodes) => {
      for (final MapEntry(:key, :value) in nodes.entries)
        if (key case YamlScalar(value: final String name))
          if (value case YamlScalar(value: final bool isOn))
            name: isOn
          else if (value case YamlScalar(value: final String severity))
            name: severity != 'disable',
    },
    _ => const {},
  };

  /// Applies the `assay:` key of [file] key by key over what the files
  /// before it set. An entry in error is reported and not applied.
  void _applyAssay(Uri file, YamlNode? assay) {
    final section = _sectionAt(file, 'assay', assay);
    if (section == null) return;
    for (final (key, value) in _entriesOf(section)) {
      switch (key) {
        case 'exclude':
          _exclude =
              _valueAt(file, 'assay.exclude', value, _excludeList) ?? _exclude;
        case 'rules':
          _applyRules(file, value);
        case 'cross_file':
          _applyCrossFile(file, value);
        default:
          _error(
            ConfigurationErrorKind.unknownKey,
            file,
            'assay.$key',
            'The `assay:` key has no key `$key`. Its keys are `exclude`, '
                '`rules` and `cross_file`.',
          );
      }
    }
  }

  void _applyRules(Uri file, YamlNode rules) {
    final section = _sectionAt(file, 'assay.rules', rules);
    if (section == null) return;
    for (final (name, value) in _entriesOf(section)) {
      final key = 'assay.rules.$name';
      final rule = _rules.find(name);
      if (rule == null) {
        _error(
          ConfigurationErrorKind.unknownRule,
          file,
          key,
          _noRuleNamed(name),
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
      for (final (parameterName, raw) in _entriesOf(parameters)) {
        _applyRuleParameter(file, rule, parameterName, raw);
      }
    }
  }

  /// What is said of [name], which no rule has: with the rule it is closest
  /// to when it reads like a slip of the pen for one.
  String _noRuleNamed(String name) {
    final closest = _closestTo(name, [
      for (final rule in _rules.rules) rule.name,
    ]);
    return closest == null
        ? 'assay has no rule named `$name`.'
        : 'assay has no rule named `$name`. Did you mean `$closest`?';
  }

  void _applyRuleParameter(Uri file, Rule rule, String name, YamlNode raw) {
    final key = 'assay.rules.${rule.name}.$name';
    final parameter = rule.parameterSchema.find(name);
    if (parameter == null) {
      _error(
        ConfigurationErrorKind.unknownRuleParameter,
        file,
        key,
        'The rule `${rule.name}` has no rule parameter named `$name`.',
      );
      return;
    }
    final value = _valueAt(file, key, raw, parameter);
    if (value != null) (_ruleValues[rule.name] ??= {})[name] = value;
  }

  void _applyCrossFile(Uri file, YamlNode checks) {
    final section = _sectionAt(file, 'assay.cross_file', checks);
    if (section == null) return;
    for (final (name, value) in _entriesOf(section)) {
      final key = 'assay.cross_file.$name';
      final check = CrossFileCheck.values
          .where((check) => check.key == name)
          .firstOrNull;
      if (check == null) {
        _error(
          ConfigurationErrorKind.unknownCrossFileCheck,
          file,
          key,
          'assay has no cross-file check named `$name`.',
        );
        continue;
      }
      if (value case YamlScalar(value: final bool enabled)) {
        _checkEnabled[check] = ConfiguredValue(enabled, file);
        continue;
      }
      final entries = _entryAt(file, key, value);
      if (entries == null) continue;
      for (final (entry, raw) in _entriesOf(entries)) {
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
      _error(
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
    final value = kind.parse(_plain(raw));
    if (value != null) return ConfiguredValue(value, file);
    _wrongType(file, key, kind.valueKind);
    return null;
  }

  /// The map written at [key] of [file], or `null` when nothing is written
  /// there, or when what is written there is not a map, which is an error.
  YamlMap? _sectionAt(Uri file, String key, YamlNode? node) {
    if (node == null || node.value == null) return null;
    if (node is YamlMap) return node;
    _wrongType(file, key, 'a map');
    return null;
  }

  /// The map written for one rule or one cross-file check at [key] of
  /// [file]. Such an entry is a map, or the short form `true` or `false`,
  /// which the caller has already taken; anything else is an error.
  YamlMap? _entryAt(Uri file, String key, YamlNode? node) {
    if (node == null || node.value == null) return null;
    if (node is YamlMap) return node;
    _wrongType(file, key, 'a map, `true` or `false`');
    return null;
  }

  void _wrongType(Uri file, String key, String expected) => _error(
    ConfigurationErrorKind.wrongType,
    file,
    key,
    'The value has the wrong type: expected $expected.',
  );

  RuleConfiguration _ruleConfiguration(Rule rule) {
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
      state: _stateOf(rule, set[_enabled.name]),
      parameters: RuleParameters(schema, {
        for (final MapEntry(:key, :value) in values.entries) key: value.value,
      }),
      parameterValues: Map.unmodifiable(values),
    );
  }

  /// Whether [rule] judges the project. [enabled] is the common rule
  /// parameter `enabled` as a file sets it, if one does.
  ConfiguredValue<RuleState> _stateOf(
    Rule rule,
    ConfiguredValue<Object>? enabled,
  ) {
    final entry = _entry;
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

  void _reportNotInPreset(Rule rule, _PluginEntry entry, Uri file) => _error(
    ConfigurationErrorKind.ruleNotInPreset,
    file,
    'assay.rules.${rule.name}.enabled',
    'The adopted preset `${entry.preset.name}` does not contain the rule '
        '`${rule.name}`, so `enabled: true` cannot switch it on. The preset '
        '`${Preset.firstContaining(rule.tier).name}` contains it.',
  );
}

/// What a project does in place of a `plugins.assay` entry of its own.
const _tuneUnderAssay =
    'switch a rule off or tune it under the top-level `assay:` key.';

/// The two kinds of value that `enabled` and `exclude` take wherever the
/// `assay:` key has them: for a rule, for a cross-file check, and
/// `assay.exclude` itself.
const BoolRuleParameter _enabled = RuleParameterSchema.enabled;
const StringListRuleParameter _excludeList = RuleParameterSchema.exclude;

/// The one of [candidates] that [name] is closest to, when it is close enough
/// to be a misspelling of it: at most a quarter of the candidate's letters
/// differ, and never fewer than two are allowed. `null` when none is.
String? _closestTo(String name, Iterable<String> candidates) {
  const lettersForOneDifference = 4;
  const alwaysAllowed = 2;
  String? closest;
  var closestDistance = 0;
  for (final candidate in candidates) {
    final byLength = candidate.length ~/ lettersForOneDifference;
    final allowed = byLength < alwaysAllowed ? alwaysAllowed : byLength;
    final distance = _editDistance(name, candidate);
    if (distance > allowed) continue;
    if (closest == null || distance < closestDistance) {
      closest = candidate;
      closestDistance = distance;
    }
  }
  return closest;
}

/// The number of single-letter insertions, deletions and replacements that
/// turn [a] into [b].
int _editDistance(String a, String b) {
  var previous = [for (var i = 0; i <= b.length; i++) i];
  for (var i = 1; i <= a.length; i++) {
    final current = [i];
    for (var j = 1; j <= b.length; j++) {
      final replaced =
          previous[j - 1] +
          (a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1);
      final inserted = current[j - 1] + 1;
      final deleted = previous[j] + 1;
      current.add(
        [replaced, inserted, deleted].reduce((x, y) => x < y ? x : y),
      );
    }
    previous = current;
  }
  return previous.last;
}

/// The entries of [map], each key as text.
Iterable<(String, YamlNode)> _entriesOf(YamlMap map) => [
  for (final MapEntry(:key, :value) in map.nodes.entries)
    ('${key is YamlNode ? key.value : key}', value),
];

/// The value of [node] as plain maps, lists and scalars.
Object? _plain(YamlNode node) => switch (node) {
  YamlMap() => {
    for (final (key, value) in _entriesOf(node)) key: _plain(value),
  },
  YamlList(:final nodes) => [for (final item in nodes) _plain(item)],
  _ => node.value,
};
