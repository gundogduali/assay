import 'package:analysis_server_plugin/plugin.dart';
import 'package:analysis_server_plugin/registry.dart';
import 'package:assay/src/plugin/rule_adapter.dart';
import 'package:assay/src/plugin/rule_parameter_provider.dart';
import 'package:assay/src/rule_registry.dart';

/// assay as the analysis server loads it: every rule of a rule registry,
/// each presented by the plugin adapter.
///
/// A rule is registered so that it is on only where an options file switches
/// it on. A rule added to the registry needs no change here.
final class AssayPlugin extends Plugin {
  /// Creates the plugin for [rules].
  ///
  /// [parameters] is where every plugin adapter learns whether its rule
  /// judges a file and under which rule parameters.
  AssayPlugin({
    required RuleRegistry rules,
    RuleParameterProvider parameters = const DefaultRuleParameters(),
  }) : _rules = rules,
       _parameters = parameters;

  final RuleRegistry _rules;
  final RuleParameterProvider _parameters;

  @override
  String get name => 'assay';

  @override
  void register(PluginRegistry registry) {
    for (final rule in _rules.rules) {
      registry.registerLintRule(RuleAdapter(rule, parameters: _parameters));
    }
  }
}
