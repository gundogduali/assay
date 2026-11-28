import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';
import 'package:assay/src/rule_core/sdk_diagnostic.dart';

/// Where the plugin adapter learns, for one rule and one file, whether the
/// rule judges the file and under which rule parameters, and whether the
/// standard analysis reports the diagnostic of the SDK that the rule
/// leaves its places to.
///
/// It is the one source of a rule's parameters, of its on/off state, of
/// its excluded paths and of the SDK diagnostics in effect in the analyzer
/// host.
abstract interface class RuleParameterProvider {
  /// The rule parameters under which [rule] judges [unit], or `null` when
  /// [rule] does not judge it: the rule is switched off for the project, or
  /// the file is in an excluded path or declares itself generated code.
  ///
  /// The analyzer runs a rule only where its own reading of the rule map
  /// switches the rule on, so this need not say whether the rule map does.
  RuleParameters? parametersFor(Rule rule, ResolvedUnit unit);

  /// Whether the rule map in effect for [unit] switches [rule] on.
  ///
  /// The analyzer does not tell one rule whether it runs another. The plugin
  /// adapter asks this of a rule that takes over the violations of the rule
  /// it presents, and runs that rule itself where it judges the file.
  bool switchesOn(Rule rule, ResolvedUnit unit);

  /// Whether the analysis that [unit] is analyzed in reports [diagnostic]
  /// itself: the SDK that runs the analysis server is a release that
  /// reports it, and the configuration in effect for [unit] has it on, by
  /// [SdkDiagnostic.isReportedUnder].
  ///
  /// The plugin adapter asks this of a rule that names a diagnostic of the
  /// SDK by its `reportedBySdk`, and leaves the rule's violations there to
  /// that diagnostic, but those of a form it leaves out.
  bool reportsSdkDiagnostic(SdkDiagnostic diagnostic, ResolvedUnit unit);
}

/// Gives every rule its default rule parameters: every rule is on, no path
/// is excluded, and no diagnostic of the SDK is reported, so that no rule
/// leaves a place to one.
final class DefaultRuleParameters implements RuleParameterProvider {
  /// Creates the provider.
  const DefaultRuleParameters();

  @override
  RuleParameters? parametersFor(Rule rule, ResolvedUnit unit) =>
      RuleParameters(rule.parameterSchema);

  @override
  bool switchesOn(Rule rule, ResolvedUnit unit) => true;

  @override
  bool reportsSdkDiagnostic(SdkDiagnostic diagnostic, ResolvedUnit unit) =>
      false;
}
