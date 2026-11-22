import 'package:assay/src/configuration/closest_name.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/configuration_error.dart';
import 'package:assay/src/configuration/preset_content.dart';
import 'package:assay/src/configuration/read_errors.dart';
import 'package:assay/src/configuration/yaml_content.dart';
import 'package:assay/src/rule_registry.dart';
import 'package:yaml/yaml.dart';

/// The `plugins.assay` entry of a preset file. No other file's entry is ever
/// in effect.
final class PluginEntry {
  PluginEntry._(this.preset, this.ruleMap);

  /// The preset the entry is the entry of, with the file it is written in.
  final AdoptedPreset preset;

  /// Its rule map: every name it lists, with whether it switches the name
  /// on.
  final Map<String, bool> ruleMap;

  /// The preset file the entry is written in.
  Uri get file => preset.file;

  /// Whether the rule map switches on the rule named [name].
  bool switchesOn(String name) => ruleMap[name] ?? false;
}

/// What an options file is to the reader: a preset file, or any other file.
final class _FileKind {
  const _FileKind.preset(AdoptedPreset this.preset) : namedLike = null;

  const _FileKind.other({this.namedLike}) : preset = null;

  /// The file [file] as the preset [preset], which it is: the shipped one,
  /// or a development variant of it as [isDevelopmentVariant] says.
  _FileKind.presetAt(
    Uri file,
    Preset preset, {
    required bool isDevelopmentVariant,
  }) : this.preset(
         AdoptedPreset(
           preset: preset,
           file: file,
           isDevelopmentVariant: isDevelopmentVariant,
         ),
       );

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

/// What a project does in place of a `plugins.assay` entry of its own.
const _tuneUnderAssay =
    'switch a rule off or tune it under the top-level `assay:` key.';

/// What the files of one read say under `plugins`: the `plugins.assay`
/// entry in effect, which only a preset carries, and the entries that are
/// written anywhere else, which are errors.
final class PluginEntries {
  /// Creates the reading of the `plugins` sections of a project whose root
  /// options file is at [_root]. [_readIncluded] gives the text of the
  /// preset a file of a preset's name is compared with, [_rules] holds the
  /// known rules, and what is wrong goes to [_errors].
  PluginEntries(this._root, this._readIncluded, this._rules, this._errors);

  /// The address of the project's root options file.
  final Uri _root;
  final String? Function(Uri address) _readIncluded;
  final RuleRegistry _rules;
  final ReadErrors _errors;

  PluginEntry? _entry;

  /// The `plugins.assay` entries of the files that are not presets, as far
  /// as no preset's entry replaced them: a preset that is included after
  /// such a file replaces its entry whole, as the analyzer reads it.
  final List<_EntryOutsidePreset> _entriesOutsidePreset = [];

  /// The `plugins.assay` entry in effect: the one of a preset file.
  PluginEntry? get inEffect => _entry;

  /// Applies the `plugins` section of [options], the content of [file]: the
  /// project's own file or a file it includes.
  ///
  /// Only a preset carries a `plugins.assay` entry. The entry of a preset
  /// file is applied as the analyzer applies it: it replaces the one in
  /// effect whole. An entry in any other file is an error, and the entry in
  /// effect stays: at once where a preset's entry is in effect, which it
  /// would replace, and once every file is applied where none is (see
  /// [checkRuleMap]). So it is where a section that is not a map would
  /// clear the entry of a preset.
  void apply(Uri file, YamlMap options) {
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
    } else {
      _applyOutsidePreset(file, kind, entry);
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
    _entry = PluginEntry._(
      preset,
      entry is YamlMap ? ruleMapOf(entry.nodes['diagnostics']) : const {},
    );
    _entriesOutsidePreset.clear();
  }

  /// Takes the `plugins` section of [file], which is of [kind] and no
  /// preset, for the error it is. [entry] is its `plugins.assay` entry, or
  /// `null` when the section is not a map.
  void _applyOutsidePreset(Uri file, _FileKind kind, YamlNode? entry) {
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
    final preset = file == _root ? null : _presetNamedLike(file);
    if (preset == null) return const _FileKind.other();
    final shipped = preset.address;
    if (file == shipped) {
      return _FileKind.presetAt(file, preset, isDevelopmentVariant: false);
    }
    final shippedContent = _contentOf(shipped);
    if (shippedContent == null) {
      _reportNotComparable(file, preset);
      return null;
    }
    final isVariant = sameContent(
      withoutPluginSource(plain(options)),
      withoutPluginSource(shippedContent),
    );
    return isVariant
        ? _FileKind.presetAt(file, preset, isDevelopmentVariant: true)
        : _FileKind.other(namedLike: preset);
  }

  /// The preset whose name the file at [file] has, or `null` when it has
  /// the name of none.
  Preset? _presetNamedLike(Uri file) {
    final name = file.pathSegments.lastOrNull;
    return Preset.values
        .where((preset) => name == '${preset.name}.yaml')
        .firstOrNull;
  }

  /// The content of the options file at [address] as plain maps, lists and
  /// scalars, or `null` when the file cannot be read or is no options file.
  Map<String, Object?>? _contentOf(Uri address) {
    final text = _readIncluded(address);
    if (text == null) return null;
    try {
      final options = loadYamlNode(text, sourceUrl: address);
      return options is YamlMap
          ? {for (final (key, value) in entriesOf(options)) key: plain(value)}
          : null;
    } on YamlException {
      return null;
    }
  }

  /// Reports that [file], which is named like [preset], cannot be compared
  /// with that preset, which cannot be read.
  void _reportNotComparable(Uri file, Preset preset) =>
      _errors.reportIncomplete(
        ConfigurationErrorKind.presetNotComparable,
        file,
        'plugins.assay',
        'This file is named like the preset `${preset.name}`, and whether '
            'it is the development variant of that preset cannot be told: '
            'the preset `${preset.address}` cannot be read to compare it '
            'with. Add `${Preset.package}` to the `dev_dependencies` of the '
            'project and fetch its packages.',
      );

  /// Reports that [file], which is of [kind] and no preset, replaces or
  /// clears at [key] the entry of the adopted preset [adopted].
  void _reportReplaces(
    Uri file,
    _FileKind kind,
    String key,
    AdoptedPreset adopted,
  ) => _errors.report(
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
  ) => _errors.report(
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
  void checkRuleMap() {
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
      if (_errors.chainIsIncomplete || _entriesOutsidePreset.isNotEmpty) return;
      _errors.report(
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
      _errors.report(
        ConfigurationErrorKind.unknownRule,
        entry.file,
        'plugins.assay.diagnostics.$name',
        noRuleNamed(name, _rules),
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
}
