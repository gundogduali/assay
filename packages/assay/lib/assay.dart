/// The rule core of assay: the interface a rule is written against, the
/// violations it returns, and the registry that lists assay's rules. With it,
/// the configuration reader that both hosts use, and the configuration it
/// returns.
library;

export 'src/configuration/configuration.dart';
export 'src/configuration/configuration_error.dart';
export 'src/configuration/configuration_reader.dart';
export 'src/rule_core/documentation.dart';
export 'src/rule_core/resolved_unit.dart';
export 'src/rule_core/rule.dart';
export 'src/rule_core/rule_parameters.dart';
export 'src/rule_core/tier.dart';
export 'src/rule_core/violation.dart';
export 'src/rule_registry.dart';
export 'src/rules/avoid_non_null_assertion.dart';
