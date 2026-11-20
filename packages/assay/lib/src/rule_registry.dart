import 'package:assay/src/rule_core/rule.dart';
import 'package:assay/src/rules/avoid_dynamic.dart';
import 'package:assay/src/rules/avoid_non_null_assertion.dart';
import 'package:assay/src/rules/avoid_swallowed_errors.dart';
import 'package:assay/src/rules/no_placeholder_implementation.dart';
import 'package:assay/src/rules/suppression_requires_justification.dart';

/// assay's rules: the one place that lists them.
///
/// Both hosts and the callers of the configuration reader take their rules
/// from here. A preset's rule map is checked against it: `core` switches on
/// exactly the blocking rules listed here.
final RuleRegistry ruleRegistry = RuleRegistry(const [
  AvoidDynamic(),
  AvoidNonNullAssertion(),
  AvoidSwallowedErrors(),
  NoPlaceholderImplementation(),
  SuppressionRequiresJustification(),
]);

/// A list of rules in which a rule is found by its name.
final class RuleRegistry {
  /// Creates a registry of [rules], kept in the order given.
  ///
  /// Throws an [ArgumentError] when two of the rules have the same name.
  RuleRegistry(Iterable<Rule> rules) : rules = List.unmodifiable(rules) {
    for (final rule in this.rules) {
      if (_byName.containsKey(rule.name)) {
        throw ArgumentError.value(
          rule.name,
          'rules',
          'Two rules have this name',
        );
      }
      _byName[rule.name] = rule;
    }
  }

  /// Every rule of the registry.
  final List<Rule> rules;

  final Map<String, Rule> _byName = {};

  /// The rule named [name], or `null` when the registry has no rule of that
  /// name.
  Rule? find(String name) => _byName[name];
}
