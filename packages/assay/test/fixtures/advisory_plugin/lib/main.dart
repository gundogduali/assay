/// The entry point of the fixture plugin: assay's plugin, loaded with one
/// advisory test rule.
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:assay/assay.dart';
import 'package:assay/src/plugin/assay_plugin.dart';

/// The plugin the analysis server loads.
final AssayPlugin plugin = AssayPlugin(
  rules: RuleRegistry(const [ReportTargetFunctions()]),
);

/// An advisory test rule that reports the name of every top-level function
/// called `target`.
final class ReportTargetFunctions extends Rule {
  /// Creates the rule.
  const ReportTargetFunctions();

  @override
  String get name => 'report_target_functions';

  @override
  Tier get tier => Tier.advisory;

  @override
  RuleScope get scope => RuleScope.dart;

  @override
  String get message => 'The function is called target.';

  @override
  String get howToFix => 'Give the function another name.';

  @override
  List<Violation> violationsIn(ResolvedUnit unit, RuleParameters parameters) =>
      [
        for (final declaration
            in unit.unit.declarations.whereType<FunctionDeclaration>())
          if (declaration.name.lexeme == 'target')
            violationAt(unit, declaration.name),
      ];
}
