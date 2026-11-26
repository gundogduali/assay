import 'package:assay/src/configuration/analyzer_sections.dart';
import 'package:assay/src/configuration/assay_key.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/plugin_entries.dart';
import 'package:assay/src/configuration/read_errors.dart';
import 'package:assay/src/rule_registry.dart';
import 'package:yaml/yaml.dart';

/// Reads the configuration of one project from the text of its root options
/// file.
///
/// [optionsFile] is the address of the root options file and [text] its
/// content: the empty text for a project that has no such file, and `null`
/// where something is at its place that cannot be read as text, which is a
/// configuration error. [readIncluded] gives the text of a file that an
/// `include:` names, or `null` when there is no such file. It is asked with
/// the address the `include:` resolves to: a `package:` address as written,
/// any other address relative to the file that includes it. [rules] holds
/// the known rules, whose names, tiers and rule parameter schemas the
/// configuration is checked against.
///
/// The reader touches no file system and reads no options file other than
/// the root one, the files its `include:` chain reaches, and the preset that
/// a file of a preset's name is compared with. It asks [readIncluded] for
/// that preset by the address `package:assay_lints/<preset>.yaml`, which is
/// how both hosts hand it the preset file the `assay_lints` package of the
/// project ships.
Configuration readConfiguration({
  required Uri optionsFile,
  required String? text,
  required String? Function(Uri address) readIncluded,
  required RuleRegistry rules,
}) {
  final reading = _Reading(optionsFile, readIncluded, rules)..readRoot(text);
  return reading.configuration();
}

/// The state of one read: what the files applied so far produce.
///
/// Files are applied as the analyzer applies them: the files a file includes
/// first, in the order written, then the file itself over them. A file that
/// the `include:` chain reaches more than once is applied where it is
/// reached first and not again, as the analyzer applies it: what a file
/// after it set over it stays.
final class _Reading {
  _Reading(
    Uri root,
    String? Function(Uri address) readIncluded,
    RuleRegistry rules,
  ) : this._(root, readIncluded, rules, ReadErrors());

  _Reading._(this._root, this._readIncluded, this._rules, this._errors)
    : _plugins = PluginEntries(_root, _readIncluded, _rules, _errors),
      _assay = AssayKey(_rules, _errors);

  /// The address of the project's root options file.
  final Uri _root;
  final String? Function(Uri address) _readIncluded;
  final RuleRegistry _rules;

  final ReadErrors _errors;

  /// What the files set in the sections the analyzer reads for itself.
  final AnalyzerSections _analyzer = AnalyzerSections();

  /// What the files say under `plugins`.
  final PluginEntries _plugins;

  /// What the files set under the `assay:` key.
  final AssayKey _assay;

  /// The files that each file of the `include:` chain includes itself.
  final Map<Uri, Set<Uri>> _included = {};

  /// The included files that were applied.
  final Set<Uri> _applied = {};

  void readRoot(String? text) {
    if (text == null) {
      _errors.unreadable(
        _root,
        'The file cannot be read: it is not a file of text in UTF-8.',
      );
      return;
    }
    final options = _optionsOf(_root, text);
    if (options == null) return;
    _applyIncludes(_root, options, {_root});
    _apply(_root, options);
  }

  Configuration configuration() {
    _plugins.checkRuleMap();
    final entry = _plugins.inEffect;
    final rules = List<RuleConfiguration>.unmodifiable(
      _rules.rules.map((rule) => _assay.ruleConfiguration(rule, entry)),
    );
    return Configuration(
      optionsFile: _root,
      preset: entry?.preset,
      ruleMapFile: entry?.file,
      exclude: _assay.exclude,
      analyzerExclude: _analyzer.exclude,
      rules: rules,
      crossFileChecks: _assay.crossFileChecks,
      assetChecks: _assay.assetChecks,
      projectFileChecks: _assay.projectFileChecks,
      gateConditions: _assay.gateConditions,
      errors: _errors.found,
      sdkLints: _analyzer.sdkLints,
      analyzerErrors: _analyzer.errors,
      languageModes: _analyzer.languageModes,
      presetFiles: Set.unmodifiable(_filesOf(entry?.file)),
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

  /// Applies what [options], the content of [file], sets itself, over what
  /// the files before it set.
  void _apply(Uri file, YamlMap options) {
    _analyzer.apply(file, options);
    _plugins.apply(file, options);
    _assay.apply(file, options.nodes['assay']);
  }

  /// The content of the options file [file], whose text is [text]. `null`
  /// when the text is not an options file, which is an error.
  YamlMap? _optionsOf(Uri file, String text) {
    final YamlNode options;
    try {
      options = loadYamlNode(text, sourceUrl: file);
    } on YamlException catch (exception) {
      _errors.unreadable(file, 'The file is not YAML: ${exception.message}');
      return null;
    }
    if (options is YamlMap) return options;
    if (options.value == null) return YamlMap();
    _errors.unreadable(file, 'The file is not a map of options.');
    return null;
  }

  /// Applies every file that [options], the content of [file], includes.
  /// [chain] holds the files that led to [file], itself included.
  void _applyIncludes(Uri file, YamlMap options, Set<Uri> chain) {
    for (final written in _includesOf(options.nodes['include'])) {
      final address = _addressOf(file, written);
      if (address == null) {
        _errors.invalidInclude(
          file,
          '`$written` is not the address of a file.',
        );
        continue;
      }
      if (chain.contains(address)) {
        _errors.invalidInclude(file, 'The file `$address` includes itself.');
        continue;
      }
      if (_applied.contains(address)) {
        (_included[file] ??= {}).add(address);
        continue;
      }
      final text = _readIncluded(address);
      if (text == null) {
        _errors.invalidInclude(file, 'The file `$address` cannot be read.');
        continue;
      }
      final included = _optionsOf(address, text);
      if (included == null) continue;
      (_included[file] ??= {}).add(address);
      _applied.add(address);
      _analyzer.open();
      _applyIncludes(address, included, {...chain, address});
      _apply(address, included);
      _analyzer.close();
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
}
