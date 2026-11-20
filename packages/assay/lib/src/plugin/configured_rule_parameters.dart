import 'package:analyzer/dart/analysis/session.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/exclusions.dart';
import 'package:assay/src/configuration/options_files.dart';
import 'package:assay/src/plugin/rule_parameter_provider.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_registry.dart';

/// Binds the plugin adapter to the `assay:` key: gives each rule what the
/// configuration of the project says about it, read with the reader that
/// assay's engine uses.
///
/// The project is the one the analyzer analyzes the file in. Its root options
/// file is the options file of that analysis root, and a `package:` address
/// is resolved as the analyzer resolves it there; a nested options file
/// configures nothing.
///
/// The analyzer applies the rule map itself: it runs a rule only where its
/// own reading of the options switches the rule on. So this provider only
/// takes away. A rule that `enabled: false` switches off judges no file, and
/// no rule judges a file in an excluded path. A configuration error takes
/// nothing away: the configuration then holds the preset's value, or the
/// default, for the entry in error, and no rule is switched off because of
/// it.
///
/// The configuration is read once for each analysis session. The analyzer
/// starts a new session whenever a file it analyzes changes, and builds its
/// analysis roots anew when an options file changes, so a changed options
/// file is read again with the analysis that follows the change.
final class ConfiguredRuleParameters implements RuleParameterProvider {
  /// Creates the provider for the known rules [rules], which the
  /// configuration is checked against.
  ConfiguredRuleParameters(this._rules);

  final RuleRegistry _rules;

  /// What each analysis session read. A session is the analyzer's to drop,
  /// and what it read goes with it.
  final Expando<_ProjectConfiguration> _bySession = Expando();

  @override
  RuleParameters? parametersFor(Rule rule, ResolvedUnit unit) {
    final session = unit.libraryElement.session;
    final project = _bySession[session] ??= _ProjectConfiguration.read(
      session,
      _rules,
    );
    return project.parametersFor(rule, unit.path);
  }
}

/// The configuration of one project with its excluded paths.
final class _ProjectConfiguration {
  _ProjectConfiguration(this._configuration, this._exclusions);

  /// Reads the configuration of the project that [session] analyzes.
  factory _ProjectConfiguration.read(
    AnalysisSession session,
    RuleRegistry rules,
  ) {
    final root = session.analysisContext.contextRoot;
    final provider = session.resourceProvider;
    final files = OptionsFiles(
      rootOptionsFile:
          root.optionsFile?.path ??
          provider.pathContext.join(root.root.path, OptionsFiles.fileName),
      resourceProvider: provider,
      packageFileOf: session.uriConverter.uriToPath,
    );
    final configuration = files.readConfiguration(rules);
    return _ProjectConfiguration(
      configuration,
      files.exclusionsOf(configuration),
    );
  }

  final Configuration _configuration;
  final Exclusions _exclusions;

  /// Whether no rule judges a file, by its path: every rule asks about the
  /// same file in turn.
  final Map<String, bool> _excluded = {};

  RuleParameters? parametersFor(Rule rule, String path) {
    final configured = _configuration.rule(rule.name);
    if (configured == null) return RuleParameters(rule.parameterSchema);
    if (configured.state.value == RuleState.switchedOff) return null;
    if ((_excluded[path] ??= _exclusions.excludesFile(path)) ||
        _exclusions.excludesFileFor(rule.name, path)) {
      return null;
    }
    return configured.parameters;
  }
}
