import 'package:analysis_server_plugin/plugin.dart';
import 'package:analysis_server_plugin/registry.dart';
import 'package:assay/src/plugin/configured_rule_parameters.dart';
import 'package:assay/src/plugin/fix_producer.dart';
import 'package:assay/src/plugin/rule_adapter.dart';
import 'package:assay/src/plugin/rule_parameter_provider.dart';
import 'package:assay/src/rule_registry.dart';

/// assay as the analysis server loads it: every rule of a rule registry,
/// each presented by the plugin adapter.
///
/// A rule is registered so that it is on only where an options file switches
/// it on, which a preset's rule map does. What the project tunes under the
/// `assay:` key reaches each plugin adapter through one provider. The fix
/// of a rule that has one is registered for the rule's diagnostic, through
/// the one wrapper for fixes. Each plugin adapter is given the rules of the
/// registry that take over the violations of its rule. A rule added to the
/// registry, or a fix or a rule taken over added to a rule, needs no change
/// here.
final class AssayPlugin extends Plugin {
  /// Creates the plugin for [rules].
  ///
  /// [parameters] is where every plugin adapter learns whether its rule
  /// judges a file and under which rule parameters. Unless given, it is the
  /// configuration of the project, read from the `assay:` key and checked
  /// against [rules].
  AssayPlugin({required RuleRegistry rules, RuleParameterProvider? parameters})
    : _rules = rules,
      _parameters = parameters ?? ConfiguredRuleParameters(rules);

  final RuleRegistry _rules;
  final RuleParameterProvider _parameters;

  @override
  String get name => 'assay';

  @override
  void register(PluginRegistry registry) {
    for (final rule in _rules.rules) {
      final adapter = RuleAdapter(
        rule,
        parameters: _parameters,
        takenOverBy: _rules.rulesTakingOver(rule),
      );
      registry.registerLintRule(adapter);
      if (rule.fix case final fix?) {
        registry.registerFixForRule(
          adapter.diagnosticCode,
          ({required context}) => FixProducer(adapter, fix, context: context),
        );
      }
    }
  }
}
