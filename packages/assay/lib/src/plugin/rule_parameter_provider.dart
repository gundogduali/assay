import 'package:assay/src/rule_core/resolved_unit.dart';
import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rule_core/rule_parameters.dart';

/// Where the plugin adapter learns, for one rule and one file, whether the
/// rule judges the file and under which rule parameters.
///
/// It is the one source of a rule's parameters, of its on/off state and of
/// its excluded paths in the analyzer host.
abstract interface class RuleParameterProvider {
  /// The rule parameters under which [rule] judges [unit], or `null` when
  /// [rule] does not judge it: the rule is switched off for the project, or
  /// the file is in an excluded path.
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
}

/// Gives every rule its default rule parameters: every rule is on, and no
/// path is excluded.
final class DefaultRuleParameters implements RuleParameterProvider {
  /// Creates the provider.
  const DefaultRuleParameters();

  @override
  RuleParameters? parametersFor(Rule rule, ResolvedUnit unit) =>
      RuleParameters(rule.parameterSchema);

  @override
  bool switchesOn(Rule rule, ResolvedUnit unit) => true;
}
