import 'dart:convert';

import 'package:assay/assay.dart';
import 'package:assay_cli/src/commands/assay_command.dart';
import 'package:assay_cli/src/commands/exit_codes.dart';
import 'package:assay_cli/src/commands/version_agreement.dart';
import 'package:assay_cli/src/project/project.dart';

/// `config`: prints the configuration in effect, which is the one both hosts
/// use: the preset, the version of the program and the version of
/// `assay_lints` the project resolves, the rules that are on and off, every
/// rule parameter with the options file its value came from, and every
/// configuration error.
///
/// It is the authoritative view of what assay judges with. The analyzer
/// still lists a rule as enabled that the project switched off under the
/// `assay:` key; this command does not.
///
/// On a configuration error it still prints what it can, with the value in
/// effect for the entry in error, and exits with the code of a configuration
/// error.
final class ConfigCommand extends AssayCommand {
  /// Creates the command.
  ConfigCommand(super.environment);

  @override
  String get name => 'config';

  @override
  String get description =>
      'Prints the configuration in effect and the file each value came from.';

  @override
  Future<int> run() async {
    if (argResults?.rest case [final first, ...]) {
      usageException('`$name` takes no argument, and was given `$first`.');
    }
    final project = Project(environment.workingDirectory);
    try {
      final configuration = project.readConfiguration(environment.rules);
      environment.out.write(
        _Printed(
          configuration,
          project,
          environment.rules,
          versionAgreementWith(project),
        ),
      );
      return configuration.hasErrors
          ? ExitCodes.configurationOrUsageError
          : ExitCodes.pass;
    } finally {
      await project.dispose();
    }
  }
}

/// A configuration as `config` prints it.
final class _Printed {
  _Printed(this._configuration, this._project, this._rules, this._versions);

  final Configuration _configuration;
  final Project _project;
  final RuleRegistry _rules;
  final VersionAgreement _versions;

  @override
  String toString() =>
      '${[_head(), _versionsBlock(), _excludedPaths(), _rulesIn('rules on', RuleState.on, withParameters: true), _rulesIn('rules switched off', RuleState.switchedOff, withOrigin: true), _rulesIn('rules the rule map does not switch on', RuleState.notSwitchedOn), _errors()].join('\n\n')}\n';

  String _head() {
    final preset = _configuration.preset;
    final ruleMap = _configuration.ruleMapFile;
    return [
      'options file: ${_project.nameOf(_configuration.optionsFile)}',
      if (preset == null)
        'preset: none'
      else if (preset.isDevelopmentVariant)
        'preset: ${preset.name}, the development variant'
      else
        'preset: ${preset.name}',
      'rule map: ${ruleMap == null ? 'none' : _project.nameOf(ruleMap)}',
    ].join('\n');
  }

  /// The version of the program and the one of the `assay_lints` package the
  /// project resolves, and what follows when they differ.
  String _versionsBlock() {
    final project = _versions.project;
    final consequence = _versions.consequence;
    return [
      'versions:',
      '  this program: assay_cli ${_versions.program}',
      if (project == null)
        '  the project resolves: no assay_lints package'
      else
        '  the project resolves: assay_lints $project',
      if (consequence != null) '  They differ, $consequence',
    ].join('\n');
  }

  String _excludedPaths() {
    final byFile = <Uri, List<String>>{};
    for (final declared in _configuration.analyzerExclude) {
      (byFile[declared.file] ??= []).add(declared.pattern);
    }
    return [
      'excluded paths:',
      '  assay.exclude: ${_value(_configuration.exclude)}',
      if (byFile.isEmpty) '  analyzer.exclude: []',
      for (final MapEntry(key: file, value: patterns) in byFile.entries)
        '  analyzer.exclude: ${jsonEncode(patterns)}  '
            '(${_project.nameOf(file)})',
    ].join('\n');
  }

  /// The block of the rules in [state], under [title].
  String _rulesIn(
    String title,
    RuleState state, {
    bool withParameters = false,
    bool withOrigin = false,
  }) {
    final rules = [
      for (final rule in _configuration.rules)
        if (rule.state.value == state) rule,
    ];
    if (rules.isEmpty) return '$title: none';
    return [
      '$title:',
      for (final rule in rules) ...[
        [
          '  ${rule.name}',
          ?_rules.find(rule.name)?.tier.name,
          if (withOrigin) _origin(rule.state),
        ].join('  '),
        if (withParameters)
          for (final MapEntry(key: parameter, :value)
              in rule.parameterValues.entries)
            // Whether the rule is on is what the blocks say.
            if (parameter != RuleParameterSchema.enabled.name)
              '    $parameter: ${_value(value)}',
      ],
    ].join('\n');
  }

  String _errors() {
    final errors = _configuration.errors;
    if (errors.isEmpty) return 'configuration errors: none';
    return [
      'configuration errors:',
      for (final error in errors)
        '  ${[_project.nameOf(error.file), ?error.key, error.message].join(': ')}',
    ].join('\n');
  }

  /// A value with the options file it came from.
  String _value(ConfiguredValue<Object> value) =>
      '${jsonEncode(value.value)}  ${_origin(value)}';

  String _origin(ConfiguredValue<Object> value) {
    final file = value.file;
    return file == null ? '(default)' : '(${_project.nameOf(file)})';
  }
}
