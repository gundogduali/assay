import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/commands/version_agreement.dart';
import 'package:assay_cli/src/project/project.dart';
import 'package:assay_cli/src/reporters/console_style.dart';

/// A configuration as `config` prints it.
final class PrintedConfiguration {
  /// Creates the text of [_configuration], the configuration of
  /// [_project] read against [_rules], with the agreement of the versions
  /// [_versions], in [_style].
  PrintedConfiguration(
    this._configuration,
    this._project,
    this._rules,
    this._versions,
    this._style, {
    required this.command,
    required this.verbose,
  });

  final Configuration _configuration;
  final Project _project;
  final RuleRegistry _rules;
  final VersionAgreement _versions;
  final ConsoleStyle _style;

  /// The command as a person calls it, which heads the text.
  final String command;

  /// Whether nothing is left out.
  final bool verbose;

  /// What a line of the head, and of the excluded paths, starts with: the
  /// label, as wide as the widest one, and two spaces.
  String _labelled(String label) =>
      '  ${_style.dim(label.padRight(_widestLabel))}  ';

  /// The width of the widest label.
  static const _widestLabel = 8;

  /// The width of what [_labelled] returns, without its colour.
  static const int _labelWidth = _widestLabel + 4;

  @override
  String toString() {
    final blocks = [
      _style.bold(command),
      _head(),
      _rulesBlock(),
      ?_crossFileChecksBlock(),
      ?_assetChecksBlock(),
      ?_gateConditionsBlock(),
      _excludedPaths(),
      _errors(),
    ];
    return '${blocks.join('\n\n')}\n';
  }

  String _head() {
    final preset = _configuration.preset;
    final ruleMap = _configuration.ruleMapFile;
    return [
      if (preset == null)
        '${_labelled('Preset')}none'
      else if (preset.isDevelopmentVariant)
        '${_labelled('Preset')}${ConsoleStyle.shown(preset.name)} '
            '(development variant)'
      else
        '${_labelled('Preset')}${ConsoleStyle.shown(preset.name)}',
      '${_labelled('Options')}${_nameOf(_configuration.optionsFile)}',
      if (verbose)
        '${_labelled('Rule map')}${ruleMap == null ? 'none' : _nameOf(ruleMap)}',
      ..._versionLines(),
    ].join('\n');
  }

  /// The version of the program beside the one of the `assay_lints` package
  /// the project resolves, and what follows when they differ.
  List<String> _versionLines() {
    final program = 'assay_cli ${_versions.program}';
    final project = _versions.project;
    final consequence = _versions.consequence;
    final label = _labelled('Versions');
    if (project == null) {
      const none = 'the project resolves no assay_lints package';
      return [
        '$label${_style.joined([program, none])}',
      ];
    }
    if (consequence == null) {
      return [
        '$label$program = assay_lints $project  '
            '${_style.green(_style.passMark)}',
      ];
    }
    return [
      '$label$program ${_style.differs} assay_lints $project  '
          '${_style.yellow(_style.noticeMark)}',
      ..._style.wrapped('They differ, $consequence', first: ' ' * _labelWidth),
    ];
  }

  /// The block of the rules: those that are on, then those that are
  /// switched off, then those the rule map does not switch on.
  String _rulesBlock() {
    List<RuleConfiguration> rulesIn(RuleState state) => [
      for (final rule in _configuration.rules)
        if (rule.state.value == state) rule,
    ];
    final on = rulesIn(RuleState.on);
    final off = rulesIn(RuleState.switchedOff);
    final notInRuleMap = rulesIn(RuleState.notSwitchedOn);
    final widest = _configuration.rules
        .map((rule) => rule.name.length)
        .fold(0, (widest, width) => width > widest ? width : widest);

    String row(String mark, RuleConfiguration rule, [String? note]) => [
      '  $mark ${rule.name.padRight(widest)}',
      ?_rules.find(rule.name)?.tier.name,
      ?note,
    ].join('  ').trimRight();

    final counts = _style.joined([
      '${on.length} on',
      '${off.length} off',
      if (notInRuleMap.isNotEmpty) '${notInRuleMap.length} $_notInRuleMap',
    ]);
    return [
      '${_style.bold('Rules')}  ${_style.chip(counts)}',
      for (final rule in on) ...[
        row(_style.green(_style.onMark), rule),
        ..._parametersOf(
          rule.parameterValues,
          _rules.find(rule.name)?.parameterSchema,
        ),
      ],
      for (final rule in off)
        row(
          _style.yellow(_style.offMark),
          rule,
          'off in ${_fileOf(rule.state)}',
        ),
      for (final rule in notInRuleMap)
        row(_style.dim(_style.offMark), rule, _notInRuleMap),
    ].join('\n');
  }

  static const _notInRuleMap = 'not in the rule map';

  /// The block of the cross-file checks, as [_checksBlock] gives it.
  String? _crossFileChecksBlock() => _checksBlock('Cross-file checks', [
    for (final configured in _configuration.crossFileChecks)
      (
        name: configured.check.key,
        enabled: configured.enabled,
        values: configured.parameterValues,
        schema: configured.check.parameterSchema,
      ),
  ]);

  /// The block of the asset checks, as [_checksBlock] gives it.
  String? _assetChecksBlock() => _checksBlock('Asset checks', [
    for (final configured in _configuration.assetChecks)
      (
        name: configured.check.key,
        enabled: configured.enabled,
        values: configured.parameterValues,
        schema: configured.check.parameterSchema,
      ),
  ]);

  /// The block of the gate conditions: how many there are, and under the
  /// measure they are on, coverage and duplication, their keys as
  /// [_parametersOf] gives them. In the summary a measure is there only
  /// where the project set a key of it not at its default, and the block
  /// is `null` where it set none.
  String? _gateConditionsBlock() {
    final conditions = _configuration.gateConditions;
    final lines = [
      for (final (measure, values, keys) in [
        ('coverage', conditions.coverageValues, _coverageKeys),
        ('duplication', conditions.duplicationValues, _duplicationKeys),
      ])
        if (_parametersOf(values, keys) case final written
            when verbose || written.isNotEmpty) ...[
          '  $measure',
          ...written,
        ],
    ];
    if (lines.isEmpty) return null;
    final count = [
      conditions.minOnNewLines.value != const Threshold.none(),
      conditions.minOverall.value != const Threshold.none(),
      conditions.maxDuplicationOnNewLines.value != const Ceiling.none(),
      conditions.maxDuplicationOverall.value != const Ceiling.none(),
    ].where((isWritten) => isWritten).length;
    return [
      '${_style.bold('Gate conditions')}  '
          '${_style.chip(ConsoleStyle.count(count, 'condition'))}',
      ...lines,
    ].join('\n');
  }

  /// The keys of the gate conditions on coverage, by their names.
  static const _coverageKeys = RuleParameterSchema(
    GateConditionsConfiguration.coverageKeys,
  );

  /// The keys of the gate conditions on duplication, by their names.
  static const _duplicationKeys = RuleParameterSchema(
    GateConditionsConfiguration.duplicationKeys,
  );

  /// The block headed [title] of [checks], each with its keys, or `null`
  /// in the summary when the project left every key of every check at its
  /// default.
  String? _checksBlock(String title, List<_ConfiguredCheck> checks) {
    final lines = [
      for (final (:name, :enabled, :values, :schema) in checks)
        if (!enabled.value)
          '  ${_style.yellow(_style.offMark)} $name  '
              'off in ${_fileOf(enabled)}'
        else ...[
          '  ${_style.green(_style.onMark)} $name',
          ..._parametersOf(values, schema),
        ],
    ];
    final off = checks.where((configured) => !configured.enabled.value);
    if (!verbose && off.isEmpty && lines.length == checks.length) return null;
    final counts = _style.joined([
      '${checks.length - off.length} on',
      '${off.length} off',
    ]);
    return [
      '${_style.bold(title)}  ${_style.chip(counts)}',
      ...lines,
    ].join('\n');
  }

  /// The lines of the rule parameters [values] of a rule, a cross-file check
  /// or an asset check that is on, or of the gate conditions on a measure,
  /// whose schema is [schema]: every one with the file its
  /// value came from when nothing is left out, and else those whose value
  /// is not the default.
  List<String> _parametersOf(
    Map<String, ConfiguredValue<Object>> values,
    RuleParameterSchema? schema,
  ) {
    return [
      for (final MapEntry(key: parameter, :value) in values.entries)
        // Whether the rule is on is what its mark says.
        if (parameter != RuleParameterSchema.enabled.name)
          if (verbose)
            ..._verboseLinesOf(parameter, value, schema?.find(parameter))
          else if (!_isDefault(value, schema?.find(parameter)))
            '      $parameter: ${_written(value.value)}',
    ];
  }

  /// The lines of the rule parameter named [name], whose kind is [kind],
  /// when nothing is left out: its [value] with the file it came from, or,
  /// of a value laid over its default part by part, each part on a line of
  /// its own with the file it came from.
  List<String> _verboseLinesOf(
    String name,
    ConfiguredValue<Object> value,
    RuleParameter<Object>? kind,
  ) {
    final parts = kind?.partsOf(value.value);
    if (parts == null) {
      return [
        '      $name: ${_written(value.value)}  ${_style.dim(_origin(value))}',
      ];
    }
    return [
      '      $name:',
      for (final MapEntry(key: part, value: written) in parts.entries)
        '        ${ConsoleStyle.shown(part)}: ${_written(written)}  '
            '${_style.dim(_originOfPart(value, part))}',
    ];
  }

  /// Where the part named [part] of [value] came from, in brackets.
  String _originOfPart(ConfiguredValue<Object> value, String part) {
    final file = value.fileOfPart[part];
    return file == null ? '(default)' : '(${_nameOf(file)})';
  }

  /// The [value] of a rule parameter as it is printed: as an options file
  /// writes it, and a limit, a threshold or a ceiling that is none in
  /// words, since there is nothing an options file writes for it. A
  /// character of it that a terminal would act on is shown.
  static String _written(Object value) => ConsoleStyle.shown(switch (value) {
    Limit(max: null) ||
    Threshold(least: null) ||
    Ceiling(most: null) => '$value',
    _ => jsonEncode(value),
  });

  /// Whether [value] is the value [parameter] has when no project chooses
  /// one. Where the rule parameter is not known, it is whether no options
  /// file sets the value.
  static bool _isDefault(
    ConfiguredValue<Object> value,
    RuleParameter<Object>? parameter,
  ) => parameter == null
      ? value.isDefault
      : jsonEncode(value.value) == jsonEncode(parameter.defaultValue);

  /// The block of the excluded paths: the patterns of `assay.exclude` and
  /// those of `analyzer.exclude`.
  String _excludedPaths() {
    final assay = _configuration.exclude;
    final byFile = <Uri, List<String>>{};
    for (final declared in _configuration.analyzerExclude) {
      (byFile[declared.file] ??= []).add(declared.pattern);
    }
    final analyzer = [
      for (final declared in _configuration.analyzerExclude) declared.pattern,
    ];
    final count = assay.value.length + analyzer.length;
    return [
      '${_style.bold('Excluded paths')}  '
          '${_style.chip(ConsoleStyle.count(count, 'pattern'))}',
      if (!verbose) ...[
        '${_labelled('assay')}${_shortened(assay.value)}',
        '${_labelled('analyzer')}${_shortened(analyzer)}',
      ] else ...[
        ..._patterns('assay', assay.value, _origin(assay)),
        if (byFile.isEmpty) '${_labelled('analyzer')}none',
        for (final MapEntry(key: file, value: patterns) in byFile.entries)
          ..._patterns('analyzer', patterns, '(${_nameOf(file)})'),
      ],
    ].join('\n');
  }

  /// The first two of [patterns], each on the line of the list whatever
  /// it holds, and how many more there are.
  static String _shortened(List<String> patterns) => patterns.isEmpty
      ? 'none'
      : [
          ...patterns.take(2).map(ConsoleStyle.shown),
          if (patterns.length > 2) '+${patterns.length - 2}',
        ].join('  ');

  /// Every one of [patterns] on a line of its own, and on one line
  /// whatever it holds, under [label] and the [origin] of the list.
  List<String> _patterns(String label, List<String> patterns, String origin) =>
      [
        '${_labelled(label)}${patterns.isEmpty ? 'none  ' : ''}'
            '${_style.dim(origin)}',
        for (final pattern in patterns) '    ${ConsoleStyle.shown(pattern)}',
      ];

  String _errors() =>
      _style.configurationErrors([
        for (final error in _configuration.errors)
          (
            file: _project.nameOf(error.file),
            key: error.key,
            message: error.message,
          ),
      ]) ??
      '${_style.green(_style.passMark)} No configuration errors';

  /// Where a value came from, in brackets.
  String _origin(ConfiguredValue<Object> value) =>
      value.isDefault ? '(default)' : '(${_fileOf(value)})';

  /// The options file that sets [value], which is not a default.
  String _fileOf(ConfiguredValue<Object> value) {
    final file = value.file;
    return file == null ? 'no options file' : _nameOf(file);
  }

  /// The name of the file at [address] as it is printed: a name is text
  /// that a project holds, and is shown as such.
  String _nameOf(Uri address) => ConsoleStyle.shown(_project.nameOf(address));
}

/// A cross-file or an asset check as `config` prints it: its name, whether
/// it is on, its keys in effect and their schema, where it has one.
typedef _ConfiguredCheck = ({
  String name,
  ConfiguredValue<bool> enabled,
  Map<String, ConfiguredValue<Object>> values,
  RuleParameterSchema? schema,
});
