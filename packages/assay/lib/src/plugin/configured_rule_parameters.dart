import 'package:analyzer/dart/analysis/session.dart';
import 'package:assay/src/configuration/configuration.dart';
import 'package:assay/src/configuration/exclusions.dart';
import 'package:assay/src/configuration/options_files.dart';
import 'package:assay/src/plugin/rule_parameter_provider.dart';
import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/sdk_diagnostic.dart';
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
/// no rule judges a file in an excluded path, nor a file that declares
/// itself generated code in its leading comment, read from the text the
/// analyzer analyzes. A configuration error takes nothing away: the
/// configuration then holds the preset's value, or the default, for the
/// entry in error, and no rule is switched off because of it. That holds for a `plugins.assay` entry outside a preset as well, and
/// for a file named like a preset that cannot be compared with it: the
/// analyzer host cannot show the error, and every rule the analyzer runs
/// still judges.
///
/// Whether the rule map switches a rule on is said only of a rule that
/// takes over the violations of another: the rule map as the reader reads
/// it, which is the analyzer's reading of a preset. A configuration in
/// error switches no rule on there, so that no violation is taken over by
/// a rule the analyzer may not run.
///
/// Whether the analysis reports a diagnostic of the SDK is said of the
/// configuration in effect and of [sdk], the release of the SDK that runs
/// the analysis server and this plugin with it. A configuration in error
/// has no diagnostic of the SDK reported there either, so that a rule
/// reports its defect where the analyzer may not.
///
/// The configuration is read once for each analysis session. The analyzer
/// starts a new session whenever a file it analyzes changes, and builds its
/// analysis roots anew when an options file changes, so a changed options
/// file is read again with the analysis that follows the change.
final class ConfiguredRuleParameters implements RuleParameterProvider {
  /// Creates the provider for the given known rules, which the
  /// configuration is checked against, in an analysis server that the SDK
  /// release [sdk] runs: the one that runs this plugin unless given.
  ConfiguredRuleParameters(this._rules, {this.sdk = .running});

  final RuleRegistry _rules;

  /// The release of the SDK that runs the analysis server, whose own
  /// diagnostics a rule leaves its places to; `null` stands for an SDK that
  /// reports none of them.
  final SdkRelease? sdk;

  /// What each analysis session read. A session is the analyzer's to drop,
  /// and what it read goes with it.
  final Expando<_ProjectConfiguration> _bySession = Expando();

  @override
  RuleParameters? parametersFor(Rule rule, ResolvedUnit unit) =>
      _projectOf(unit).parametersFor(rule, unit);

  @override
  bool switchesOn(Rule rule, ResolvedUnit unit) =>
      _projectOf(unit).switchesOn(rule);

  @override
  bool reportsSdkDiagnostic(SdkDiagnostic diagnostic, ResolvedUnit unit) =>
      _projectOf(unit).reports(diagnostic, sdk);

  /// The configuration of the project that [unit] is analyzed in, read once
  /// for its analysis session.
  _ProjectConfiguration _projectOf(ResolvedUnit unit) {
    final session = unit.libraryElement.session;
    return _bySession[session] ??= _ProjectConfiguration.read(session, _rules);
  }
}

/// The options files of the project that [session] analyzes, as the analyzer
/// host reads them.
///
/// The root options file is the options file of the analysis root. A
/// `package:` address is resolved as the analyzer resolves it for the
/// project, through the session's own converter. That is also how the
/// configuration reader gets the preset the `assay_lints` package of the
/// project ships, at `package:assay_lints/<preset>.yaml`, to compare a
/// development variant with; a project without the `assay_lints` package
/// among its packages has no such file.
OptionsFiles optionsFilesOf(AnalysisSession session) {
  final root = session.analysisContext.contextRoot;
  final provider = session.resourceProvider;
  return OptionsFiles(
    rootOptionsFile:
        root.optionsFile?.path ??
        provider.pathContext.join(root.root.path, OptionsFiles.fileName),
    resourceProvider: provider,
    packageFileOf: session.uriConverter.uriToPath,
  );
}

/// The configuration of one project with its excluded paths.
final class _ProjectConfiguration {
  _ProjectConfiguration(this._configuration, this._exclusions);

  /// Reads the configuration of the project that [session] analyzes.
  factory _ProjectConfiguration.read(
    AnalysisSession session,
    RuleRegistry rules,
  ) {
    final files = optionsFilesOf(session);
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

  RuleParameters? parametersFor(Rule rule, ResolvedUnit unit) {
    final configured = _configuration.rule(rule.name);
    if (configured == null) return RuleParameters(rule.parameterSchema);
    if (configured.state.value == RuleState.switchedOff) return null;
    final path = unit.path;
    if ((_excluded[path] ??= _exclusions.excludesFile(
          path,
          text: unit.content,
        )) ||
        _exclusions.excludesFileFor(rule.name, path)) {
      return null;
    }
    return configured.parameters;
  }

  /// Whether the rule map in effect switches [rule] on. A configuration in
  /// error switches no rule on here: where the reader and the analyzer may
  /// read the rule map apart, no rule takes over another's violations, and
  /// the analyzer host reports them both rather than neither.
  bool switchesOn(Rule rule) =>
      !_configuration.hasErrors &&
      (_configuration.rule(rule.name)?.isOn ?? false);

  /// Whether the analysis of the SDK release [sdk] reports [diagnostic]
  /// under the configuration.
  bool reports(SdkDiagnostic diagnostic, SdkRelease? sdk) =>
      diagnostic.isReportedUnder(_configuration, sdk: sdk);
}
